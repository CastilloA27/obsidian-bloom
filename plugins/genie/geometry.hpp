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

    // Everything the motion picker can change (hl.plugin.genie.tune); defaults = what ships.
    struct STune {
        double minimizeMs  = 520.0;
        double restoreMs   = 640.0;
        double tipWidth    = 44.0; // px, how wide the stream is where it enters the bulge
        double squeezeEnd  = 0.36; // sides are fully bent in at this point of the warp
        double slideStart  = 0.22; // the window starts to pour at this point
        double pinch       = 2.4;  // >1: the stream gets thin early and stays thin (liquid), 1: plain funnel
        double damping     = 0.72; // restore: <1 lands with a soft overshoot, 1 lands dead
        double sag         = 34.0; // px the bottom edge swings past its place on that overshoot
        double drip        = 95.0; // px the middle of the bottom edge sags down first, reaching for the bulge
        double tail        = 1.0;  // 0..1: how much the last bit closes into a drop instead of a flat end
        double slow        = 1.0;  // recording only: plays everything n times slower
    };

    constexpr int    ROWS         = 48;   // the funnel curves vertically, so rows need density
    constexpr int    COLS         = 16;   // the drip curves the bottom edge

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

    // Restore: a damped spring from 1 (in the bulge) to 0 (window); dips below 0 when damping < 1.
    // p is 0..1 over restoreMs; scaled so the spring has settled (< 0.5 %) at p = 1.
    inline double springDown(double p, double damping) {
        p = clamp01(p);
        if (p >= 1.0)
            return 0.0;
        p               = std::pow(p, 1.45); // leave the bulge gathering speed instead of at full speed
        const double Z  = std::clamp(damping, 0.3, 0.999);
        const double W  = 5.3 / Z;
        const double WD = W * std::sqrt(1 - Z * Z);
        return std::exp(-Z * W * p) * (std::cos(WD * p) + (Z * W / WD) * std::sin(WD * p));
    }
    // Time (0..1) at which an animation has warp amount t, so a reversed animation carries on from where it is
    inline double inverseEase(double t) {
        double lo = 0, hi = 1;
        for (int i = 0; i < 30; ++i) {
            const double M = (lo + hi) / 2;
            (easeInOut(M) < t ? lo : hi) = M;
        }
        return lo;
    }
    inline double inverseSpring(double t, double damping) { // first crossing: search the falling part only
        double lo = 0;
        while (lo < 1 && springDown(lo, damping) > t)
            lo += 0.002;
        return std::min(lo, 1.0);
    }

    // True if the warp makes sense: the target must be below the window's top edge.
    inline bool usable(const CBox& box, const Vector2D& target) {
        return box.w > 1 && box.h > 1 && target.y - box.y > 8.0;
    }

    // Position of grid point (u, v) of `box` at warp amount t, flowing into `target`.
    // t < 0 is the restore's overshoot: the bottom edge swings a little past its place.
    inline Vector2D point(const CBox& box, const Vector2D& target, double u, double v, double t, const STune& tune = {}) {
        if (t < 0) {
            const double MID = 4.0 * u * (1.0 - u); // the middle of the edge swings furthest, like a drop letting go
            return {box.x + u * box.w, box.y + v * box.h - t * tune.sag * 4.0 * v * v * v * (0.35 + 0.65 * MID)};
        }
        t                    = clamp01(t);
        const double SQUEEZE = smoothstep(0.0, tune.squeezeEnd, t);
        const double SLIDE   = smoothstep(tune.slideStart, 1.0, t);
        const double DY      = std::max(target.y - box.y, 1.0);

        const double MID  = 4.0 * u * (1.0 - u);
        const double DRIP = tune.drip * MID * MID * v * v * v * smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.25, 0.6, t));
        const double Y    = std::min(target.y, box.y + v * box.h + SLIDE * DY + DRIP);
        const double N  = clamp01((Y - box.y) / DY); // 0 at the funnel mouth, 1 at the bulge
        const double E  = 1.0 - std::pow(1.0 - smoothstep(0.0, 1.0, N), tune.pinch);
        const double LF = lerp(box.x, target.x - tune.tipWidth / 2, E);
        const double RF = lerp(box.x + box.w, target.x + tune.tipWidth / 2, E);
        const double L  = lerp(box.x, LF, SQUEEZE);
        const double R  = lerp(box.x + box.w, RF, SQUEEZE);
        // Late in the pour the trailing end rounds off like the last of a liquid
        const double CLOSE = tune.tail * smoothstep(0.42, 0.85, t) * (1.0 - std::sqrt(std::min(1.0, v / 0.4)));
        return {lerp(lerp(L, R, u), (L + R) / 2, CLOSE), Y};
    }

    // Fades out over the last stretch so the collapsed sliver never lingers
    inline double alpha(double t) {
        return 1.0 - smoothstep(0.88, 1.0, t);
    }

    // Everything the warp can touch: the window plus a strip down to the bulge
    inline CBox extents(const CBox& box, const Vector2D& target, const STune& tune = {}) {
        const double X1 = std::min(box.x, target.x - tune.tipWidth / 2);
        const double Y1 = std::min(box.y, target.y);
        const double X2 = std::max(box.x + box.w, target.x + tune.tipWidth / 2);
        const double Y2 = std::max(box.y + box.h + tune.sag, target.y);
        return CBox{X1, Y1, X2 - X1, Y2 - Y1}.expand(2);
    }
}
