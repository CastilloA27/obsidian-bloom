CXX ?= g++
MOC ?= $(shell pkg-config --variable=libexecdir Qt6Core)/moc
KF = -I/usr/include/KF6/KColorScheme -I/usr/include/KF6/KConfig -I/usr/include/KF6/KConfigCore -I/usr/include/KF6/KConfigGui
CFLAGS_QT = $(shell pkg-config --cflags Qt6Widgets Qt6DBus) $(KF)
glass-style.so: glass-style.cpp glass-style.json
	$(MOC) $(CFLAGS_QT) glass-style.cpp -o glass-style.moc
	$(CXX) -std=c++20 -O2 -Wall -Wextra -shared -fPIC -I. $(CFLAGS_QT) glass-style.cpp -o $@ $(shell pkg-config --libs Qt6Widgets Qt6DBus) -lKF6ColorScheme -lKF6ConfigCore
