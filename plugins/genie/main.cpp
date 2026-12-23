// Obsidian Bloom genie warp (SPEC build item 10).
// Minimize: the window bends into a funnel and pours into the dock bulge (bottom-center of its monitor).
// Restore: the same warp in reverse. Implemented as a Hyprland window transformer (the same mechanism
// Hyprland's own wobble uses): Hyprland renders the window into a buffer, we draw that buffer back
// through a warped mesh.
//
// Lua (from glue.lua):
//   hl.plugin.genie.minimize(window_or_address) -> true if the animation started
//   hl.plugin.genie.restore(window_or_address)  -> true if the animation started
//   hl.plugin.genie.duration("minimize"|"restore") -> ms, so the glue hides the window at the right moment
//   hl.plugin.genie.tune({ minimizeMs = 420, ... }) -> change the motion live (motion picker)
// The glue moves the window to/from the hidden workspace; this plugin only draws.

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowEffectsController.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/ClearPassElement.hpp>
#include <hyprland/src/render/transformer/Transformer.hpp>
#include <hyprland/src/render/transformer/TransformerList.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>

#include <lua.hpp>

#include <chrono>
#include <format>
#include <string>

#include "geometry.hpp"

inline HANDLE PHANDLE = nullptr;

static GenieGeometry::STune g_tune;
// After a minimize finishes, keep drawing nothing until the window is hidden and faded out
constexpr double HOLD_MS = 700.0;

namespace Render {
    class CObGenieTransformer : public IWindowTransformer {
      public:
        CObGenieTransformer(PHLWINDOWREF window) : m_window(window) {}
        virtual ~CObGenieTransformer() = default;

        void start(bool minimizing) {
            const auto PWINDOW = m_window.lock();
            if (!PWINDOW)
                return;
            const auto PMONITOR = PWINDOW->m_monitor.lock();
            if (!PMONITOR)
                return;
            // Target: bottom-center of the window's monitor (where the dock bulge sits), stored
            // relative to the window box so it works in both global and monitor-local coordinates.
            const CBox     BOX    = PWINDOW->getFullWindowBoundingBox();
            const Vector2D TARGET = PMONITOR->m_position + Vector2D{PMONITOR->m_size.x / 2.0, PMONITOR->m_size.y};
            m_targetRel           = TARGET - BOX.pos();
            // Reversed half-way (minimize clicked again, or restored early): carry on from the current shape
            double begin = 0.0;
            if (m_active && m_minimizing != minimizing) {
                const double NOW = std::clamp(warp(), 0.0, 1.0);
                begin            = minimizing ? GenieGeometry::inverseEase(NOW) : GenieGeometry::inverseSpring(NOW, g_tune.damping);
            }
            m_minimizing = minimizing;
            m_start      = std::chrono::steady_clock::now() -
                std::chrono::duration_cast<std::chrono::steady_clock::duration>(std::chrono::duration<double, std::milli>(begin * durationMs()));
            m_active              = GenieGeometry::usable(BOX, TARGET);
        }

        void stop() {
            m_active = false;
        }

        bool running() const {
            return m_active;
        }

        double durationMs() const {
            return (m_minimizing ? g_tune.minimizeMs : g_tune.restoreMs) * g_tune.slow;
        }

        // Warp amount for "now": 0 = normal window, 1 = fully inside the bulge, < 0 = restore overshoot
        double warp() const {
            const double MS = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - m_start).count();
            if (m_minimizing)
                return GenieGeometry::easeInOut(MS / durationMs());
            return GenieGeometry::springDown(MS / durationMs(), g_tune.damping);
        }

        // Called every tick; returns false once finished (Hyprland then drops the transformer)
        bool tick() {
            if (!m_active)
                return false;
            const auto PWINDOW = m_window.lock();
            if (!PWINDOW) {
                m_active = false;
                return false;
            }
            const double MS = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - m_start).count();
            g_pHyprRenderer->damageWindow(PWINDOW, true);
            // After a minimize keep drawing nothing for HOLD_MS even once the glue has moved the window away: Hyprland
            // fades it out with its workspace, which flashed a ghost of the window at its old place.
            const bool DONE = MS > durationMs() + (m_minimizing ? HOLD_MS * g_tune.slow : 0.0);
            if (DONE) {
                m_active = false;
                g_pHyprRenderer->damageWindow(PWINDOW, true); // last frame at the normal size
            }
            if (const auto PMONITOR = PWINDOW->m_monitor.lock())
                PMONITOR->scheduleFrame(Aquamarine::IOutput::AQ_SCHEDULE_ANIMATION);
            return m_active;
        }

        virtual SWindowTransformBuffer transform(CRenderContext& ctx, const SWindowTransformBuffer& in, const SWindowTransformContext& context) {
            if (!m_active || context.standalone || context.renderingSnapshot || !context.monitor || !in.framebuffer || !in.framebuffer->getTexture())
                return in;

            const double   T      = warp();
            const CBox     BOX    = context.currentBox;
            const Vector2D TARGET = BOX.pos() + m_targetRel;
            const double   SCALE  = context.monitor->m_scale;

            const double   CANVASPADDING = 1.0 / SCALE;
            const auto     OUTPUTCANVAS  = pixelBoxForLogical(context.outputBox.copy().expand(CANVASPADDING), SCALE);
            if (OUTPUTCANVAS.empty())
                return in;

            const auto OUT = g_pHyprRenderer->getWorkBuffer(ctx, OUTPUTCANVAS.size());
            if (!OUT)
                return {.framebuffer = in.framebuffer, .box = in.box, .success = false};

            const CBox     OUTPUTBOX      = GenieGeometry::extents(BOX, TARGET, g_tune).scale(SCALE);
            const CBox     LOCALOUTPUTBOX = OUTPUTBOX.copy().translate(-OUTPUTCANVAS.pos());
            const Vector2D TEXSIZE        = in.framebuffer->getTexture()->m_size;
            if (OUTPUTBOX.empty() || TEXSIZE.x <= 0 || TEXSIZE.y <= 0)
                return in;

            // Mesh: positions normalized to OUTPUTBOX, texture coordinates from the unwarped window
            std::vector<SMeshRenderVertex> vertices;
            vertices.reserve(GenieGeometry::ROWS * GenieGeometry::COLS * 6);
            const auto vert = [&](int cx, int cy) -> SMeshRenderVertex {
                const double   U   = double(cx) / GenieGeometry::COLS;
                const double   V   = double(cy) / GenieGeometry::ROWS;
                const Vector2D POS = GenieGeometry::point(BOX, TARGET, U, V, T, g_tune) * SCALE;
                const Vector2D TEX = Vector2D{BOX.x + U * BOX.w, BOX.y + V * BOX.h} * SCALE - in.box.pos();
                return {
                    .x = float((POS.x - OUTPUTBOX.x) / OUTPUTBOX.w),
                    .y = float((POS.y - OUTPUTBOX.y) / OUTPUTBOX.h),
                    .u = float(TEX.x / TEXSIZE.x),
                    .v = float(TEX.y / TEXSIZE.y),
                };
            };
            for (int y = 0; y < GenieGeometry::ROWS; ++y)
                for (int x = 0; x < GenieGeometry::COLS; ++x) {
                    vertices.emplace_back(vert(x, y));
                    vertices.emplace_back(vert(x, y + 1));
                    vertices.emplace_back(vert(x + 1, y));
                    vertices.emplace_back(vert(x + 1, y));
                    vertices.emplace_back(vert(x, y + 1));
                    vertices.emplace_back(vert(x + 1, y + 1));
                }

            GL::CFramebufferBindingGuard bindings{g_pHyprRenderer->glBackend()};
            auto                         state      = ctx.saveDrawState();
            auto&                        renderData = ctx.m_data;
            g_pHyprRenderer->bindFB(ctx, OUT);
            renderData.damage = CRegion{0, 0, sc<int>(OUTPUTCANVAS.w), sc<int>(OUTPUTCANVAS.h)};
            renderData.fbSize = OUTPUTCANVAS.size();
            g_pHyprRenderer->setProjectionType(ctx, RPT_EXPORT);

            g_pHyprRenderer->draw(ctx, CClearPassElement::SClearData{CHyprColor(0, 0, 0, 0)});
            const float ALPHA = float(GenieGeometry::alpha(T));
            if (ALPHA > 0.001F)
                GL::g_pHyprOpenGL->renderTextureMesh(ctx, in.framebuffer->getTexture(), LOCALOUTPUTBOX, vertices,
                                                     GL::CHyprOpenGLImpl::STextureRenderData{
                                                         .damage        = &renderData.damage,
                                                         .a             = ALPHA,
                                                         .allowCustomUV = true,
                                                     });
            return {.framebuffer = OUT, .box = OUTPUTCANVAS};
        }

        virtual int priority() const {
            return 20; // after wobble (10): the genie warps whatever wobble produced
        }
        virtual bool active() const {
            return m_active;
        }
        virtual bool blocksDirectScanout() const {
            return m_active;
        }
        virtual CBox transformedExtents(const CBox& currentBox) const {
            if (!m_active)
                return currentBox;
            return GenieGeometry::extents(currentBox, currentBox.pos() + m_targetRel, g_tune);
        }
        virtual CBox sourceBoxForOutput(const CBox& outputBox, const CBox& inputBox) const {
            return inputBox; // every output pixel can sample anywhere in the window
        }

      private:
        PHLWINDOWREF                          m_window;
        Vector2D                              m_targetRel;
        bool                                  m_minimizing = true;
        bool                                  m_active     = false;
        std::chrono::steady_clock::time_point m_start;
    };
}

static CHyprSignalListener g_tickListener;

static void tickAll() {
    bool any = false;
    for (auto const& w : Desktop::windowState()->windows()) {
        if (!w)
            continue;
        if (auto G = w->effects().transformers()->get<Render::CObGenieTransformer>())
            any = G->tick() || any;
        w->effects().transformers()->removeInactive();
    }
    if (any && Animation::mgr())
        Animation::mgr()->requestTick();
}

static PHLWINDOW windowFromLua(lua_State* L) {
    // Accept the HL.Window userdata the Lua API hands out, or an "0x..." / "address:0x..." string
    if (auto* ref = static_cast<PHLWINDOWREF*>(luaL_testudata(L, 1, "HL.Window")))
        return ref->lock();
    if (!lua_isstring(L, 1))
        return nullptr;
    std::string addr = lua_tostring(L, 1);
    if (addr.starts_with("address:"))
        addr = addr.substr(8);
    for (auto const& w : Desktop::windowState()->windows())
        if (w && std::format("0x{:x}", reinterpret_cast<uintptr_t>(w.get())) == addr)
            return w;
    return nullptr;
}

static int startGenie(lua_State* L, bool minimizing) {
    const auto PWINDOW = windowFromLua(L);
    if (!PWINDOW || !PWINDOW->mapped()) {
        lua_pushboolean(L, false);
        return 1;
    }
    auto& list = PWINDOW->effects().transformers();
    auto  G    = list->get<Render::CObGenieTransformer>();
    if (!G)
        G = list->emplace<Render::CObGenieTransformer>(PHLWINDOWREF{PWINDOW});
    G->start(minimizing);
    if (!G->running()) {
        list->removeInactive();
        lua_pushboolean(L, false);
        return 1;
    }
    g_pHyprRenderer->damageWindow(PWINDOW, true);
    if (const auto PMONITOR = PWINDOW->m_monitor.lock())
        PMONITOR->scheduleFrame(Aquamarine::IOutput::AQ_SCHEDULE_ANIMATION);
    if (Animation::mgr())
        Animation::mgr()->requestTick();
    lua_pushboolean(L, true);
    return 1;
}

static int luaMinimize(lua_State* L) {
    return startGenie(L, true);
}
static int luaRestore(lua_State* L) {
    return startGenie(L, false);
}

static int luaDuration(lua_State* L) {
    const bool RESTORE = std::string{luaL_optstring(L, 1, "minimize")} == "restore";
    lua_pushnumber(L, (RESTORE ? g_tune.restoreMs : g_tune.minimizeMs) * g_tune.slow);
    return 1;
}
static int luaTune(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    const auto num = [L](const char* key, double& out, double lo, double hi) {
        lua_getfield(L, 1, key);
        if (lua_isnumber(L, -1))
            out = std::clamp(double(lua_tonumber(L, -1)), lo, hi);
        lua_pop(L, 1);
    };
    num("minimizeMs", g_tune.minimizeMs, 80, 3000);
    num("restoreMs", g_tune.restoreMs, 80, 3000);
    num("tipWidth", g_tune.tipWidth, 8, 400);
    num("squeezeEnd", g_tune.squeezeEnd, 0.05, 1);
    num("slideStart", g_tune.slideStart, 0, 0.9);
    num("pinch", g_tune.pinch, 0.5, 5);
    num("damping", g_tune.damping, 0.3, 1);
    num("sag", g_tune.sag, 0, 120);
    num("drip", g_tune.drip, 0, 300);
    num("tail", g_tune.tail, 0, 1);
    num("slow", g_tune.slow, 1, 50);
    return 0;
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;
    if (std::string{__hyprland_api_get_hash()} != std::string{__hyprland_api_get_client_hash()}) {
        HyprlandAPI::addNotification(PHANDLE, "[genie] Version mismatch: rebuild against the running Hyprland", CHyprColor{1.0, 0.2, 0.2, 1.0}, 5000);
        throw std::runtime_error("[genie] version mismatch");
    }
    HyprlandAPI::addLuaFunction(PHANDLE, "genie", "minimize", luaMinimize);
    HyprlandAPI::addLuaFunction(PHANDLE, "genie", "restore", luaRestore);
    HyprlandAPI::addLuaFunction(PHANDLE, "genie", "duration", luaDuration);
    HyprlandAPI::addLuaFunction(PHANDLE, "genie", "tune", luaTune);
    g_tickListener = Event::bus()->m_events.tick.listen([] { tickAll(); });
    return {"genie", "Genie minimize/restore into the dock bulge (Obsidian Bloom)", "Obsidian Bloom", "0.2"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    // Drop our transformers so no window keeps a pointer into this unloaded library
    for (auto const& w : Desktop::windowState()->windows()) {
        if (!w)
            continue;
        if (auto G = w->effects().transformers()->get<Render::CObGenieTransformer>()) {
            G->stop();
            w->effects().transformers()->removeInactive();
            g_pHyprRenderer->damageWindow(w, true);
        }
    }
    g_tickListener.reset();
}
