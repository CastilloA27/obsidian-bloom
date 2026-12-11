#pragma once
// Pure snap geometry: which zone a cursor position arms, and where that zone puts the window.
// No Hyprland dependencies so it can be unit-tested on its own.
#include <hyprutils/math/Box.hpp>
#include <hyprutils/math/Vector2D.hpp>

namespace SnapGeometry {
    using Hyprutils::Math::CBox;
    using Hyprutils::Math::Vector2D;

    // Spec: 12 px between snapped windows, 16 px from the frame; preview fades in over ~120 ms.
    constexpr double EDGE        = 6.0;   // px from the screen edge that arms a snap
    constexpr double EDGE_SHARED = 16.0;  // edges that continue onto another monitor: the cursor slides past fast
    constexpr double CORNER      = 140.0; // px along an edge that counts as a corner
    constexpr double FRAME_GAP   = 16.0;
    constexpr double WINDOW_GAP  = 12.0;

    enum class eZone { NONE, LEFT, RIGHT, TOP_LEFT, TOP_RIGHT, BOTTOM_LEFT, BOTTOM_RIGHT, MAXIMIZE };


    struct SEdges { double l = EDGE, r = EDGE, t = EDGE, b = EDGE; };

    inline eZone zoneFor(const Vector2D& p, const CBox& mon, const SEdges& e = {}) {
        const bool left = p.x <= mon.x + e.l, right = p.x >= mon.x + mon.w - e.r;
        const bool top = p.y <= mon.y + e.t, bottom = p.y >= mon.y + mon.h - e.b;
        const bool nearTop = p.y <= mon.y + CORNER, nearBottom = p.y >= mon.y + mon.h - CORNER;
        const bool nearLeft = p.x <= mon.x + CORNER, nearRight = p.x >= mon.x + mon.w - CORNER;
        if ((left && nearTop) || (top && nearLeft)) return eZone::TOP_LEFT;
        if ((right && nearTop) || (top && nearRight)) return eZone::TOP_RIGHT;
        if ((left && nearBottom) || (bottom && nearLeft)) return eZone::BOTTOM_LEFT;
        if ((right && nearBottom) || (bottom && nearRight)) return eZone::BOTTOM_RIGHT;
        if (left) return eZone::LEFT;
        if (right) return eZone::RIGHT;
        if (top) return eZone::MAXIMIZE;
        return eZone::NONE;
    }

    inline CBox boxFor(eZone z, const CBox& area) {
        // area = monitor minus bars; inset by the frame gap, split with the window gap
        const double x = area.x + FRAME_GAP, y = area.y + FRAME_GAP;
        const double w = area.w - 2 * FRAME_GAP, h = area.h - 2 * FRAME_GAP;
        const double hw = (w - WINDOW_GAP) / 2.0, hh = (h - WINDOW_GAP) / 2.0;
        const double rx = x + hw + WINDOW_GAP, by = y + hh + WINDOW_GAP;
        switch (z) {
            case eZone::LEFT: return {x, y, hw, h};
            case eZone::RIGHT: return {rx, y, hw, h};
            case eZone::TOP_LEFT: return {x, y, hw, hh};
            case eZone::TOP_RIGHT: return {rx, y, hw, hh};
            case eZone::BOTTOM_LEFT: return {x, by, hw, hh};
            case eZone::BOTTOM_RIGHT: return {rx, by, hw, hh};
            case eZone::MAXIMIZE: return {x, y, w, h};
            default: return {};
        }
    }

}
