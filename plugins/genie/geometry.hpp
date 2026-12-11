#pragma once
// Pure genie-warp geometry (SPEC build item 10). No Hyprland dependencies so it can be unit-tested.
//
// A window is a grid of points (u across, v down, both 0..1). As t goes 0 -> 1 the window
// first bends into a funnel whose narrow end is the dock bulge, then slides down the funnel;
// rows that reach the bulge pile up there, which is what gives the "poured into the dock" look.
// Minimize plays t 0 -> 1, restore plays 1 -> 0.
#include <hyprutils/math/Box.hpp>
#include <hyprutils/math/Vector2D.hpp>

#include <algorithm>
#include <cmath>

namespace GenieGeometry {
    using Hyprutils::Math::CBox;
    using Hyprutils::Math::Vector2D;

    constexpr double TARGET_WIDTH = 40.0; // px, about the width of the bulge
    constexpr int    ROWS         = 48;   // the funnel curves vertically, so rows need density
    constexpr int    COLS         = 6;    // each row is a straight span, so few columns are enough

    inline double clamp01(double x) {
        return std::clamp(x, 0.0, 1.0);
    }
    inline double smoothstep(double a, double b, double x) {
        const double T = clamp01((x - a) / (b - a));
        return T * T * (3.0 - 2.0 * T);
    }
    inline double lerp(double a, double b, double t) {
        return a + (b - a) * t;
    }
    // Ease used on the time axis: quick start, soft landing (close to the prototype's ease-out)
    inline double easeInOut(double p) {
        p = clamp01(p);
        return p < 0.5 ? 4 * p * p * p : 1 - std::pow(-2 * p + 2, 3) / 2;
    }

    // True if the warp makes sense: the target must be below the window's top edge.
    inline bool usable(const CBox& box, const Vector2D& target) {
        return box.w > 1 && box.h > 1 && target.y - box.y > 8.0;
    }

    // Position of grid point (u, v) of `box` at warp amount t, flowing into `target`.
    inline Vector2D point(const CBox& box, const Vector2D& target, double u, double v, double t) {
        t                    = clamp01(t);
        const double SQUEEZE = smoothstep(0.0, 0.45, t); // sides bend in first
        const double SLIDE   = smoothstep(0.2, 1.0, t);  // then everything slides down the funnel
        const double DY      = std::max(target.y - box.y, 1.0);

        const double Y  = std::min(target.y, box.y + v * box.h + SLIDE * DY);
        const double N  = clamp01((Y - box.y) / DY); // 0 at the funnel mouth, 1 at the bulge
        const double E  = smoothstep(0.0, 1.0, N);
        const double LF = lerp(box.x, target.x - TARGET_WIDTH / 2, E);
        const double RF = lerp(box.x + box.w, target.x + TARGET_WIDTH / 2, E);
        const double L  = lerp(box.x, LF, SQUEEZE);
        const double R  = lerp(box.x + box.w, RF, SQUEEZE);
        return {lerp(L, R, u), Y};
    }

    // Fades out over the last stretch so the collapsed sliver never lingers
    inline double alpha(double t) {
        return 1.0 - smoothstep(0.88, 1.0, t);
    }

    // Everything the warp can touch: the window plus a strip down to the bulge
    inline CBox extents(const CBox& box, const Vector2D& target) {
        const double X1 = std::min(box.x, target.x - TARGET_WIDTH / 2);
        const double Y1 = std::min(box.y, target.y);
        const double X2 = std::max(box.x + box.w, target.x + TARGET_WIDTH / 2);
        const double Y2 = std::max(box.y + box.h, target.y);
        return CBox{X1, Y1, X2 - X1, Y2 - Y1}.expand(2);
    }
}
