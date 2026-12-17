CXXFLAGS ?= -O2
CXXFLAGS += -shared -fPIC -std=c++2b -Wno-c++11-narrowing
ifeq ($(CXX),g++)
    CXXFLAGS += --no-gnu-unique
endif
INCLUDES = `pkg-config --cflags pixman-1 libdrm hyprland libinput libudev wayland-server xkbcommon lua`

genie.so: main.cpp geometry.hpp
	$(CXX) $(CXXFLAGS) $(INCLUDES) main.cpp -o $@

clean:
	rm -f genie.so
.PHONY: clean
