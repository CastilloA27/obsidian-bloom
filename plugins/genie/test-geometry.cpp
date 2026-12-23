// Unit test for the genie geometry: g++ -std=c++2b test-geometry.cpp $(pkg-config --cflags --libs hyprutils) && ./a.out
#include "geometry.hpp"
#include <cstdio>
#include <cmath>
using namespace GenieGeometry;
static int fails = 0;
static void expect(const char* name, bool ok) {
    if (!ok) {
        std::printf("FAIL %s\n", name);
        fails++;
    }
}
static bool near(Vector2D a, Vector2D b, double eps = 0.01) {
    return std::abs(a.x - b.x) < eps && std::abs(a.y - b.y) < eps;
}

int main() {
    const CBox     WIN{200, 100, 800, 500};
    const Vector2D BULGE{960, 1080};

    // t = 0: untouched window
    expect("t0 top-left", near(point(WIN, BULGE, 0, 0, 0), {200, 100}));
    expect("t0 bottom-right", near(point(WIN, BULGE, 1, 1, 0), {1000, 600}));

    // t = 1: every point sits on the bulge, inside its width
    for (double u : {0.0, 0.5, 1.0})
        for (double v : {0.0, 0.5, 1.0}) {
            const auto P = point(WIN, BULGE, u, v, 1);
            expect("t1 on bulge y", std::abs(P.y - BULGE.y) < 0.01);
            expect("t1 within bulge x", P.x >= BULGE.x - STune{}.tipWidth / 2 - 0.01 && P.x <= BULGE.x + STune{}.tipWidth / 2 + 0.01);
        }

    // Mid-way: the bottom edge is narrower than the top edge (the funnel), and nothing goes past the bulge
    {
        const double T      = 0.5;
        const double TOPW   = point(WIN, BULGE, 1, 0, T).x - point(WIN, BULGE, 0, 0, T).x;
        const double BOTW   = point(WIN, BULGE, 1, 1, T).x - point(WIN, BULGE, 0, 1, T).x;
        expect("mid funnel narrows", BOTW < TOPW);
        for (int i = 0; i <= ROWS; ++i)
            expect("mid never below bulge", point(WIN, BULGE, 0.5, double(i) / ROWS, T).y <= BULGE.y + 0.01);
    }

    // Monotonic: the bottom-left corner only ever moves toward the bulge
    {
        double last = 1e9;
        for (int i = 0; i <= 20; ++i) {
            const auto   P = point(WIN, BULGE, 0, 1, i / 20.0);
            const double D = std::hypot(P.x - BULGE.x, P.y - BULGE.y);
            expect("monotonic approach", D <= last + 0.01);
            last = D;
        }
    }

    // Extents contain both the window and the bulge
    {
        const auto E = extents(WIN, BULGE);
        expect("extents window", E.x <= WIN.x && E.y <= WIN.y && E.x + E.w >= WIN.x + WIN.w);
        expect("extents bulge", E.y + E.h >= BULGE.y && E.x <= BULGE.x - STune{}.tipWidth / 2);
    }

    expect("alpha", alpha(0) == 1.0 && alpha(1) < 0.001 && alpha(0.5) == 1.0);
    expect("usable", usable(WIN, BULGE) && !usable(CBox{0, 1075, 100, 5}, BULGE));
    expect("ease ends", std::abs(easeInOut(0)) < 1e-9 && std::abs(easeInOut(1) - 1) < 1e-9);

    // Restore spring: starts in the bulge, overshoots a little, ends exactly at rest
    {
        double lowest = 1;
        for (int i = 0; i <= 200; ++i)
            lowest = std::min(lowest, springDown(i / 200.0, STune{}.damping));
        expect("spring start", std::abs(springDown(0, 0.72) - 1) < 1e-9);
        expect("spring end", springDown(1, 0.72) == 0.0 && std::abs(springDown(0.999, 0.72)) < 0.006);
        expect("spring overshoot small", lowest < -0.01 && lowest > -0.2);
        expect("critically damped never overshoots", springDown(0.6, 1.0) > -1e-6);
        const auto E = extents(WIN, BULGE);
        for (double u : {0.0, 0.5, 1.0})
            expect("overshoot stays in extents", point(WIN, BULGE, u, 1, -0.2).y <= E.y + E.h);
    }
    // Reversing half-way continues from the same shape
    for (double t : {0.1, 0.5, 0.9}) {
        expect("inverse ease", std::abs(easeInOut(inverseEase(t)) - t) < 1e-4);
        expect("inverse spring", std::abs(springDown(inverseSpring(t, 0.72), 0.72) - t) < 0.02);
    }

    if (fails) {
        std::printf("%d genie geometry checks failed\n", fails);
        return 1;
    }
    std::printf("genie geometry: all checks passed\n");
    return 0;
}
