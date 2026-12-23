// Obsidian Bloom snap-assist (SPEC build item 2).
// While a floating window is dragged: touching a screen edge shows a purple glass preview zone;
// releasing snaps the window there. Left/right edge = half, corners = quarter, top edge = maximize.
// Built against the pinned Hyprland in CI; behaviour is applied through Hyprland's own Lua dispatchers.

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/lua/ConfigManager.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/RectPassElement.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/debug/log/Logger.hpp>

#include "geometry.hpp"
#include "keyboard.hpp"

#include <format>
#include <optional>

inline HANDLE PHANDLE = nullptr;

namespace {
    using namespace SnapGeometry;
    // Spec: 12 px between snapped windows, 16 px from the frame; preview fades in over ~120 ms.
    constexpr double FADE_MS     = 120.0;
    constexpr double DWELL_MS    = 350.0; // edges shared with another monitor need a short hold, so crossing monitors doesn't snap
    constexpr int    ROUNDING    = 16;
    constexpr int    TITLE_BAR   = 30; // hyprbars bar_height: drawn above the window's own box, so a zone must leave room for it (maximize.lua does the same)
    const CHyprColor ZONE_COLOR{160.0 / 255.0, 32.0 / 255.0, 240.0 / 255.0, 0.28}; // accent #A020F0

    struct SState {
        eZone                     zone = eZone::NONE;
        CBox                      box;      // logical, global
        PHLMONITORREF             monitor;
        PHLWINDOWREF              window;
        std::chrono::steady_clock::time_point shownAt;
        // a zone at a shared edge waits here until the cursor has held it for DWELL_MS
        eZone                     pendingZone = eZone::NONE;
        CBox                      pendingBox;
        PHLMONITORREF             pendingMonitor;
        std::chrono::steady_clock::time_point pendingSince;
        CHyprSignalListener       dragMotion, renderStage, dragEnded, mouseButton, keyboardFocus;
        UP<SEventLoopDoLaterLock> laterClick, laterFocus; // dropped with the plugin, so nothing runs after an unload
    };
    SState g;

    void damage(const CBox& b) {
        if (b.w > 0 && b.h > 0)
            g_pHyprRenderer->damageBox(b.copy().expand(4));
    }

    void setZone(eZone z, const CBox& box, PHLMONITOR mon) {
        if (z == g.zone && box == g.box)
            return;
        damage(g.box);
        if (g.zone == eZone::NONE && z != eZone::NONE)
            g.shownAt = std::chrono::steady_clock::now();
        g.zone    = z;
        g.box     = box;
        g.monitor = mon;
        damage(g.box);
    }

    // True if the edge the cursor is pressed against continues onto another monitor
    bool touchesSharedEdge(const Vector2D& p, PHLMONITOR mon) {
        const auto b      = mon->logicalBox();
        auto       other  = [&](double x, double y) {
            const auto m = State::monitorState()->query().vec(Vector2D{x, y}).run();
            return m && m != mon && m->logicalBox().containsPoint(Vector2D{x, y});
        };
        if (p.x <= b.x + EDGE_SHARED && other(b.x - 2, p.y)) return true;
        if (p.x >= b.x + b.w - EDGE_SHARED && other(b.x + b.w + 2, p.y)) return true;
        if (p.y <= b.y + EDGE_SHARED && other(p.x, b.y - 2)) return true;
        if (p.y >= b.y + b.h - EDGE_SHARED && other(p.x, b.y + b.h + 2)) return true;
        return false;
    }

    bool draggingWindow() {
        const auto& dc = g_layoutManager->dragController();
        if (!dc || dc->mode() != MBIND_MOVE || !dc->dragThresholdReached())
            return false;
        const auto target = dc->target();
        return target && target->window();
    }

    // Driven by the drag controller's own motion signal: it only fires while a drag is live. (The generic
    // mouse-move event also fires once right after a drag ends, which used to clear the zone before release.)
    void onDragMotion() {
        if (!draggingWindow()) {
            g.pendingZone = eZone::NONE;
            setZone(eZone::NONE, {}, nullptr);
            return;
        }
        const auto win = g_layoutManager->dragController()->target()->window();
        if (!win->isFloating()) // tiled drags keep Hyprland's own behaviour
            return;
        g.window       = win;
        const auto pos = Pointer::mgr()->untransformedPosition();
        const auto mon = State::monitorState()->query().vec(pos).run();
        if (!mon) {
            setZone(eZone::NONE, {}, nullptr);
            return;
        }
        // Wider arming band on edges another monitor continues past (left/right of the middle screen)
        const auto mb    = mon->logicalBox();
        auto       other = [&](double x, double y) {
            const auto m = State::monitorState()->query().vec(Vector2D{x, y}).run();
            return m && m != mon && m->logicalBox().containsPoint(Vector2D{x, y});
        };
        const SEdges edges{.l = other(mb.x - 2, pos.y) ? EDGE_SHARED : EDGE, .r = other(mb.x + mb.w + 2, pos.y) ? EDGE_SHARED : EDGE,
                           .t = other(pos.x, mb.y - 2) ? EDGE_SHARED : EDGE, .b = other(pos.x, mb.y + mb.h + 2) ? EDGE_SHARED : EDGE};
        const auto zone = zoneFor(pos, mb, edges);
        if (zone != g.zone && zone != g.pendingZone)
            LOG(Log::DEBUG, "[snap-assist] cursor {:.0f},{:.0f} on {} -> zone {}", pos.x, pos.y, mon->m_name, (int)zone);
        const auto box  = boxFor(zone, mon->logicalBoxMinusReserved());
        if (zone != eZone::NONE && touchesSharedEdge(pos, mon)) {
            if (g.pendingZone != zone) {
                g.pendingZone    = zone;
                g.pendingBox     = box;
                g.pendingMonitor = mon;
                g.pendingSince   = std::chrono::steady_clock::now();
                setZone(eZone::NONE, {}, nullptr);
                damage(box); // keeps frames coming so the hold can complete without further mouse motion
            }
            return;
        }
        g.pendingZone = eZone::NONE;
        setZone(zone, box, mon);
    }

    void evalLua(const std::string& code) {
        if (Config::mgr()->type() != Config::CONFIG_LUA)
            return;
        auto lua = dynamicPointerCast<Config::Lua::CConfigManager>(WP<Config::IConfigManager>(Config::mgr()));
        if (auto res = lua->eval(code); res && !res->empty() && *res != "ok")
            LOG(Log::ERR, "[snap-assist] {} -> {}", code, *res);
    }

    void onDragEnded() {
        const auto zone = g.zone;
        const auto box  = g.box;
        const auto win  = g.window.lock();
        g.pendingZone = eZone::NONE;
        setZone(eZone::NONE, {}, nullptr);
        LOG(Log::DEBUG, "[snap-assist] drag ended, zone {}", (int)zone);
        if (!win)
            return;
        const auto sel = std::format("\"address:0x{:x}\"", reinterpret_cast<uintptr_t>(win.get()));
        if (zone == eZone::NONE) {
            // A maximized window dragged away by its bar: restore its size under the cursor (maximize.lua)
            g_pEventLoopManager->doLater([sel] { evalLua(std::format("if OB and OB.after_drag then OB.after_drag({}) end", sel)); });
            return;
        }
        // Defer: let Hyprland finish its own drag-end bookkeeping before we move the window
        g_pEventLoopManager->doLater([zone, box, sel] {
            if (zone == eZone::MAXIMIZE) {
                // Our own maximize (fills the usable area, stays a normal floating window); see maximize.lua
                evalLua(std::format("OB.maximize({}, \"set\")", sel));
                return;
            }
            evalLua(std::format("if OB and OB.unmark_maximized then OB.unmark_maximized({}) end", sel));
            evalLua(std::format("hl.dispatch(hl.dsp.window.resize({{ x = {}, y = {}, window = {} }}))", (int)box.w, (int)box.h - TITLE_BAR, sel));
            evalLua(std::format("hl.dispatch(hl.dsp.window.move({{ x = {}, y = {}, window = {} }}))", (int)box.x, (int)box.y + TITLE_BAR, sel));
        });
    }

    void onRenderStage(const Event::SRenderStageEvent& e) {
        if (e.stage == RENDER_LAST_MOMENT && g.pendingZone != eZone::NONE && e.monitor == g.pendingMonitor.lock()) {
            const auto held = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - g.pendingSince).count();
            if (held >= DWELL_MS && draggingWindow()) {
                setZone(g.pendingZone, g.pendingBox, e.monitor);
                g.pendingZone = eZone::NONE;
            } else
                damage(g.pendingBox);
        }
        if (e.stage != RENDER_LAST_MOMENT || g.zone == eZone::NONE || !e.context || e.monitor != g.monitor.lock())
            return;
        const auto mon = e.monitor;
        const auto ms  = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - g.shownAt).count();
        const auto a   = std::clamp(ms / FADE_MS, 0.0, 1.0);
        auto       col = ZONE_COLOR;
        col.a *= a;
        CBox local = g.box.copy().translate(-mon->m_position).scale(mon->m_scale).round();
        // Same way Hyprland adds its own last-moment rects: queue into this frame's pass
        e.context->get().m_pass.add(makeUnique<CRectPassElement>(
            CRectPassElement::SRectData{.box = local, .color = col, .round = (int)(ROUNDING * mon->m_scale), .roundingPower = 2.4F, .blur = true}));
        if (a < 1.0)
            damage(g.box); // keep animating the fade-in
    }
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;
    if (std::string{__hyprland_api_get_hash()} != std::string{__hyprland_api_get_client_hash()}) {
        HyprlandAPI::addNotification(PHANDLE, "[snap-assist] Version mismatch: rebuild against the running Hyprland", CHyprColor{1.0, 0.2, 0.2, 1.0}, 5000);
        throw std::runtime_error("[snap-assist] version mismatch");
    }
    g.dragMotion  = g_layoutManager->dragController()->m_events.motion.listen([] { onDragMotion(); });
    g.renderStage = Event::bus()->m_events.render.stage.listen([](const Event::SRenderStageEvent& e) { onRenderStage(e); });
    g.dragEnded   = g_layoutManager->dragController()->m_events.ended.listen([] { onDragEnded(); });
    // the "after" checks wait until Hyprland has finished handling the event itself
    g.mouseButton   = Event::bus()->m_events.input.mouse.button.listen([](const IPointer::SButtonEvent& e, Event::SCallbackInfo&) {
        if (e.state != WL_POINTER_BUTTON_STATE_PRESSED)
            return;
        KeyboardKeeper::beforeClick();
        g.laterClick = g_pEventLoopManager->doLaterLock([] { KeyboardKeeper::afterClick(); });
    });
    g.keyboardFocus = g_pSeatManager->m_events.keyboardFocusChange.listen([] {
        if (!g_pSeatManager->m_state.keyboardFocus)
            g.laterFocus = g_pEventLoopManager->doLaterLock([] { KeyboardKeeper::afterFocusChange(); });
    });
    return {"snap-assist", "Edge/corner/top snapping with a live preview zone (Obsidian Bloom)", "Obsidian Bloom", "0.1"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    damage(g.box);
    g = {};
}
