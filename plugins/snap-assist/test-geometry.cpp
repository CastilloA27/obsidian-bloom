// Unit test for snap geometry: g++ -std=c++2b test-geometry.cpp $(pkg-config --cflags --libs hyprutils) && ./a.out
#include "geometry.hpp"
#include <cstdio>
#include <cmath>
using namespace SnapGeometry;
static int fails = 0;
static void expectZone(const char* name, Vector2D p, eZone want, const CBox& mon) {
    auto got = zoneFor(p, mon);
    if (got != want) { std::printf("FAIL zone %s: got %d want %d\n", name, (int)got, (int)want); fails++; }
}
static void expectBox(const char* name, CBox got, double x, double y, double w, double h) {
    if (std::abs(got.x - x) > .01 || std::abs(got.y - y) > .01 || std::abs(got.w - w) > .01 || std::abs(got.h - h) > .01) {
        std::printf("FAIL box %s: got %.1f,%.1f %.1fx%.1f want %.1f,%.1f %.1fx%.1f\n", name, got.x, got.y, got.w, got.h, x, y, w, h); fails++;
    }
}
int main() {
    const CBox acer{1920, 0, 1920, 1080};          // centre monitor in the owner's layout
    const CBox area{1920, 42, 1920, 1038};         // minus a 42 px bar on top
    expectZone("middle", {2880, 540}, eZone::NONE, acer);
    expectZone("left edge", {1920, 540}, eZone::LEFT, acer);
    expectZone("left edge +6", {1926, 540}, eZone::LEFT, acer);
    expectZone("left edge +7", {1927, 540}, eZone::NONE, acer);
    expectZone("right edge", {3839, 540}, eZone::RIGHT, acer);
    expectZone("top edge", {2880, 0}, eZone::MAXIMIZE, acer);
    expectZone("bottom edge (no zone)", {2880, 1079}, eZone::NONE, acer);
    expectZone("top-left via left edge", {1920, 100}, eZone::TOP_LEFT, acer);
    expectZone("top-left via top edge", {2000, 0}, eZone::TOP_LEFT, acer);
    expectZone("top-right", {3839, 50}, eZone::TOP_RIGHT, acer);
    expectZone("bottom-left", {1920, 1000}, eZone::BOTTOM_LEFT, acer);
    expectZone("bottom-right via bottom", {3800, 1079}, eZone::BOTTOM_RIGHT, acer);
    // Boxes: 16 px from the frame, 12 px between windows
    const double W = 1920 - 32, H = 1038 - 32, HW = (W - 12) / 2, HH = (H - 12) / 2;
    expectBox("left", boxFor(eZone::LEFT, area), 1936, 58, HW, H);
    expectBox("right", boxFor(eZone::RIGHT, area), 1936 + HW + 12, 58, HW, H);
    expectBox("max", boxFor(eZone::MAXIMIZE, area), 1936, 58, W, H);
    expectBox("bottom-right", boxFor(eZone::BOTTOM_RIGHT, area), 1936 + HW + 12, 58 + HH + 12, HW, HH);
    // halves tile exactly: left.right + gap == right.x, and right edge sits 16 px from the frame
    auto l = boxFor(eZone::LEFT, area), r = boxFor(eZone::RIGHT, area);
    expectBox("gap", {l.x + l.w + 12, 0, 0, 0}, r.x, 0, 0, 0);
    expectBox("frame", {r.x + r.w, 0, 0, 0}, 1920 + 1920 - 16, 0, 0, 0);
    std::printf(fails ? "%d FAILED\n" : "all snap geometry tests passed\n", fails);
    return fails ? 1 : 0;
}
