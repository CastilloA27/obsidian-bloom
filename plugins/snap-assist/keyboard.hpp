// Keeps the keyboard with the active window, and clicks with the window under the pointer.
// When a popup closes on one monitor, Hyprland looks for a new keyboard owner on that monitor only. If the
// pointer rests on the bar, the dock or bare desktop it finds none: the window on the other monitor still
// looks active, but nothing receives the keys. Clicking it doesn't help either, because Hyprland skips
// refocusing a window it already counts as active. With follow_mouse = 2 nothing else repairs that.
#pragma once

#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/ViewStateTracker.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>

namespace KeyboardKeeper {
    inline bool onLayer(SP<CWLSurfaceResource> s) {
        const auto surf = s ? Desktop::View::CWLSurface::fromResource(s) : nullptr;
        const auto view = surf ? surf->view() : nullptr;
        return view && view->type() == Desktop::View::VIEW_TYPE_LAYER_SURFACE;
    }

    // The active window, if it may have the keyboard right now. Never one on a hidden workspace: focusing that would show it.
    inline PHLWINDOW candidate() {
        const auto w = Desktop::focusState()->window();
        if (!w || !validMapped(w) || !w->m_workspace || !w->m_workspace->visible())
            return nullptr;
        if (g_pSessionLockManager->isSessionLocked() || !g_pInputManager->m_exclusiveKeyboardLSes.empty() || g_pSeatManager->m_seatGrab)
            return nullptr;
        return w;
    }

    // Before a click is delivered: Hyprland only looks up what is under the pointer when the pointer moves. After a
    // minimize the hidden window stayed the target, so a click with a still mouse went to it instead of the visible one.
    inline void beforeClick() {
        if (!g_pInputManager->isConstrained() && !g_pSessionLockManager->isSessionLocked()) // leave games' locked pointers alone
            g_pInputManager->simulateMouseMovement();
    }

    // Nobody has the keyboard although a window is active
    inline void afterFocusChange() {
        if (g_pSeatManager->m_state.keyboardFocus)
            return;
        if (const auto w = candidate())
            Desktop::focusState()->fullWindowFocus(w, Desktop::FOCUS_REASON_FFM);
    }

    // The active window was clicked while a panel, or nobody, had the keyboard
    inline void afterClick() {
        const auto kb = g_pSeatManager->m_state.keyboardFocus.lock();
        if ((kb && !onLayer(kb)) || onLayer(g_pSeatManager->m_state.pointerFocus.lock()))
            return;
        const auto w = candidate();
        if (!w)
            return;
        const auto under = Desktop::viewState()->hitTest().windowAt(g_pInputManager->getMouseCoordsInternal(),
                                                                    Desktop::View::ALLOW_FLOATING | Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS);
        if (under == w)
            Desktop::focusState()->fullWindowFocus(w, Desktop::FOCUS_REASON_CLICK_DOWN);
    }
}
