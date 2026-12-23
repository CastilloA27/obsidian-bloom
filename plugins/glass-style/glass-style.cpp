// Obsidian Bloom's Qt style for KDE apps: Breeze that follows the desktop's colours live, plus frosted glass
// for Dolphin. A thin proxy: every colour comes from the live palette, and anything not touched here looks and
// behaves like Breeze. Only the session's kdeglobals selects it (apply-mode), so Plasma keeps plain Breeze.
//
// ObsidianBreeze: Breeze + live colours. Outside Plasma nothing tells a running KDE app that the colour scheme
//   changed, so an open Dolphin stayed dark after a switch to day; here apply-mode's signal reloads it.
// ObsidianGlass: the same, and in Dolphin (the compositor blurs whatever is behind):
//   - the window background is see-through, the file view lets it shine through
//   - Places is a floating rounded card
//   - hovered and selected items are glass tiles with a thin bright rim and a soft halo
//   Other KDE apps stay opaque: some of them draw with OpenGL or QML.
#include <KColorScheme>
#include <KConfigGroup>
#include <KSharedConfig>
#include <QAbstractScrollArea>
#include <QApplication>
#include <QDBusConnection>
#include <QDockWidget>
#include <QEvent>
#include <QMainWindow>
#include <QPainter>
#include <QPainterPath>
#include <QProxyStyle>
#include <QStandardPaths>
#include <QStyleOption>
#include <QStylePlugin>
#include <QTimer>
#include <QToolBar>

namespace {
bool dark(const QPalette &p) { return p.color(QPalette::Window).lightnessF() < 0.5; }
QColor withAlpha(QColor c, qreal a) { c.setAlphaF(a); return c; }

class GlassStyle : public QProxyStyle {
    Q_OBJECT
public:
    explicit GlassStyle(bool glass)
        : QProxyStyle(QStringLiteral("breeze"))
        , m_on(glass && QCoreApplication::applicationName() == QLatin1String("dolphin"))
    {
        if (m_on) {
            qApp->installEventFilter(this);
            QTimer::singleShot(0, this, [] { readableSelection(qApp->palette()); });   // after KDE set its own palette
        }
        QDBusConnection::sessionBus().connect(QString(), QStringLiteral("/KGlobalSettings"), QStringLiteral("org.kde.KGlobalSettings"),
                                              QStringLiteral("notifyChange"), this, SLOT(settingsChanged(int, int)));
    }

    using QProxyStyle::polish;
    using QProxyStyle::unpolish;
    void polish(QWidget *w) override {
        QProxyStyle::polish(w);
        if (!on())
            return;
        if (qobject_cast<QMainWindow *>(w) && w->isWindow()) {
            w->setAttribute(Qt::WA_TranslucentBackground);
        } else if (isPlaces(w)) {
            w->setContentsMargins(kGap + kPad, kPad, kPad, kGap + kPad);   // room for the card around the list
        } else if (isGlassViewport(w)) {
            w->setAutoFillBackground(false);
        }
    }

    // Installed on the application: Dolphin creates its native window before polish() runs, and a window
    // created without the translucent flag stays opaque, so the flag goes on with the window's first event.
    bool eventFilter(QObject *o, QEvent *e) override {
        if (!o->isWidgetType())
            return false;
        auto *w = static_cast<QWidget *>(o);
        const bool main = w->isWindow() && qobject_cast<QMainWindow *>(w);
        if (main && !w->testAttribute(Qt::WA_WState_Created) && !w->testAttribute(Qt::WA_TranslucentBackground))
            w->setAttribute(Qt::WA_TranslucentBackground);
        if (e->type() == QEvent::Paint && (main || isPlaces(w))) {
            QPainter p(w);
            if (main) {
                p.setCompositionMode(QPainter::CompositionMode_Source);
                p.fillRect(w->rect(), withAlpha(w->palette().color(QPalette::Window), dark(w->palette()) ? 0.55 : 0.62));
                p.setCompositionMode(QPainter::CompositionMode_SourceOver);
                band(&p, w);
            } else {
                card(&p, w);
                return true;
            }
        }
        return false;
    }

    void drawPrimitive(PrimitiveElement el, const QStyleOption *opt, QPainter *p, const QWidget *w) const override {
        if (el == PE_PanelItemViewItem && on()) {
            if (auto *v = qstyleoption_cast<const QStyleOptionViewItem *>(opt)) {
                tile(p, v);
                return;
            }
        } else if (on() && w) {
            if (el == PE_IndicatorDockWidgetResizeHandle || (el == PE_Frame && w->inherits("KFilePlacesView")))
                return;   // the card's own edge is the divider
            if (el == PE_FrameFocusRect && w->inherits("KItemListContainer")) {   // keyboard position, same shape as the tiles
                const QRectF r = QRectF(opt->rect).adjusted(0.5, 0.5, -0.5, -0.5);
                p->save();
                p->setRenderHint(QPainter::Antialiasing);
                p->setBrush(Qt::NoBrush);
                p->setPen(withAlpha(opt->palette.color(QPalette::Highlight), 0.55));
                p->drawRoundedRect(r, radius(r), radius(r));
                p->restore();
                return;
            }
            if (el == PE_PanelLineEdit && w->inherits("KUrlNavigator")) {
                field(p, opt);
                return;
            }
        }
        QProxyStyle::drawPrimitive(el, opt, p, w);
    }

    void drawControl(ControlElement el, const QStyleOption *opt, QPainter *p, const QWidget *w) const override {
        if (on() && el == CE_Splitter)
            return;
        QProxyStyle::drawControl(el, opt, p, w);
    }

    void drawComplexControl(ComplexControl cc, const QStyleOptionComplex *opt, QPainter *p, const QWidget *w) const override {
        if (cc == CC_ScrollBar && on()) {
            if (auto *b = qstyleoption_cast<const QStyleOptionSlider *>(opt)) {
                scrollBar(p, b, w);
                return;
            }
        }
        QProxyStyle::drawComplexControl(cc, opt, p, w);
    }

private Q_SLOTS:
    // Load the session's current colour scheme again (day/night, song colours). An app's own choice still wins.
    void settingsChanged(int type, int) {
        if (type != 0)   // PaletteChanged
            return;
        auto app = KSharedConfig::openConfig();
        app->reparseConfiguration();
        const QString id = app->group(QStringLiteral("UiSettings")).readEntry("ColorScheme", QString());
        const QString path = id.isEmpty() ? QString()
            : QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("color-schemes/%1.colors").arg(id));
        if (path.isEmpty())
            return;
        auto scheme = KSharedConfig::openConfig(path);
        scheme->reparseConfiguration();   // song colours rewrite the same file
        qApp->setProperty("KDE_COLOR_SCHEME_PATH", path);
        const QPalette pal = KColorScheme::createApplicationPalette(scheme);
        if (on())
            readableSelection(pal);
        else
            qApp->setPalette(pal);
    }

private:
    // The scheme's selected-text colour is made for a solid accent background. On our see-through tiles it can vanish
    // (white on pale lilac by day), so labels keep the normal text colour; text fields still select on solid accent.
    static void readableSelection(QPalette pal) {
        const QPalette fields = pal;
        for (auto g : {QPalette::Active, QPalette::Inactive, QPalette::Disabled})
            pal.setColor(g, QPalette::HighlightedText, pal.color(g, QPalette::Text));
        qApp->setPalette(pal);
        qApp->setPalette(fields, "QLineEdit");
    }
    static constexpr int kGap = 6, kPad = 6;
    bool m_on;
    bool on() const { return m_on; }
    static bool isPlaces(const QWidget *w) { return qobject_cast<const QDockWidget *>(w) && w->objectName() == QLatin1String("placesDock"); }
    // The scroll viewports of the file view (a QGraphicsView inside a KItemListContainer) and of Places.
    static bool isGlassViewport(const QWidget *w) {
        auto *area = qobject_cast<const QAbstractScrollArea *>(w->parentWidget());
        if (!area || area->viewport() != w)
            return false;
        return area->inherits("KFilePlacesView") || area->inherits("KItemListContainer")
            || (area->parentWidget() && area->parentWidget()->inherits("KItemListContainer"));
    }

    // The toolbar sits on a lighter frosted strip with a hairline under it.
    static void band(QPainter *p, const QWidget *w) {
        int bottom = 0;
        for (auto *t : w->findChildren<QToolBar *>(Qt::FindDirectChildrenOnly))
            if (t->isVisible() && t->orientation() == Qt::Horizontal && t->y() < 80)
                bottom = qMax(bottom, t->geometry().bottom() + 1);
        if (!bottom)
            return;
        const bool d = dark(w->palette());
        QLinearGradient g(0, 0, 0, bottom);
        g.setColorAt(0, withAlpha(Qt::white, d ? 0.075 : 0.50));
        g.setColorAt(1, withAlpha(Qt::white, d ? 0.025 : 0.20));
        p->fillRect(0, 0, w->width(), bottom, g);
        p->fillRect(0, bottom - 1, w->width(), 1, withAlpha(d ? Qt::white : w->palette().color(QPalette::Text), 0.10));
    }

    static void card(QPainter *p, const QWidget *w) {
        const bool d = dark(w->palette());
        const QColor accent = w->palette().color(QPalette::Active, QPalette::Highlight);
        p->setRenderHint(QPainter::Antialiasing);
        const QRectF r = QRectF(w->rect()).adjusted(kGap + 0.5, kGap / 2 + 0.5, -0.5, -kGap - 0.5);
        // frosted card lit by the accent from the top left, brightest along its upper rim
        p->setPen(Qt::NoPen);
        p->setBrush(withAlpha(Qt::white, d ? 0.045 : 0.42));
        p->drawRoundedRect(r, 14, 14);
        QLinearGradient g(r.topLeft(), r.bottomRight());
        g.setColorAt(0, withAlpha(accent, d ? 0.26 : 0.20));
        g.setColorAt(0.55, withAlpha(accent, d ? 0.09 : 0.07));
        g.setColorAt(1, withAlpha(accent, d ? 0.15 : 0.12));
        p->setBrush(g);
        QLinearGradient rim(r.topLeft(), r.bottomLeft());
        rim.setColorAt(0, d ? withAlpha(accent.lighter(170), 0.55) : withAlpha(Qt::white, 0.95));
        rim.setColorAt(0.35, withAlpha(d ? accent.lighter(130) : accent, 0.22));
        rim.setColorAt(1, withAlpha(accent, 0.18));
        p->setPen(QPen(QBrush(rim), 1));
        p->drawRoundedRect(r, 14, 14);
    }

    static void field(QPainter *p, const QStyleOption *o) {
        const bool d = dark(o->palette), focus = o->state & State_HasFocus;
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        p->setBrush(withAlpha(Qt::white, d ? 0.06 : 0.45));
        p->setPen(focus ? withAlpha(o->palette.color(QPalette::Highlight), 0.9)
                        : withAlpha(d ? Qt::white : o->palette.color(QPalette::Text), 0.12));
        p->drawRoundedRect(QRectF(o->rect).adjusted(0.5, 0.5, -0.5, -0.5), 8, 8);
        p->restore();
    }

    // A slim rounded handle, no groove and no divider line.
    void scrollBar(QPainter *p, const QStyleOptionSlider *b, const QWidget *w) const {
        if (b->minimum == b->maximum)
            return;
        QRectF r = proxy()->subControlRect(CC_ScrollBar, b, SC_ScrollBarSlider, w);
        const bool hot = b->state & State_MouseOver, held = b->state & State_Sunken;
        const qreal t = hot || held ? 6 : 4;
        r = b->orientation == Qt::Vertical ? QRectF(r.center().x() - t / 2, r.y() + 2, t, r.height() - 4)
                                           : QRectF(r.x() + 2, r.center().y() - t / 2, r.width() - 4, t);
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        p->setPen(Qt::NoPen);
        p->setBrush(held ? b->palette.color(QPalette::Highlight) : withAlpha(b->palette.color(QPalette::Text), hot ? 0.45 : 0.22));
        p->drawRoundedRect(r, t / 2, t / 2);
        p->restore();
    }

    static qreal radius(const QRectF &r) { return qMin<qreal>(10, r.height() / 3); }

    static void tile(QPainter *p, const QStyleOptionViewItem *v) {
        const bool hover = v->state & State_MouseOver, sel = v->state & State_Selected;
        if (!hover && !sel) {
            if (v->backgroundBrush.style() != Qt::NoBrush)
                p->fillRect(v->rect, v->backgroundBrush);
            return;
        }
        const bool d = dark(v->palette);
        const QColor accent = v->palette.color(QPalette::Active, QPalette::Highlight);
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        const QRectF r = QRectF(v->rect).adjusted(0.5, 0.5, -0.5, -0.5);
        const qreal rad = radius(r);
        p->setClipRect(v->rect, Qt::IntersectClip);
        // halo: a few wider, fainter outlines (they stay inside the item, nothing outside gets repainted)
        p->setBrush(Qt::NoBrush);
        for (int i = 1; i <= 4; ++i) {
            p->setPen(QPen(withAlpha(accent, (hover ? 0.26 : 0.15) / i), 1 + 2 * i));
            p->drawRoundedRect(r, rad, rad);
        }
        QLinearGradient g(r.topLeft(), r.bottomLeft());
        const qreal a = sel ? (hover ? 0.46 : 0.34) : 0.22;
        g.setColorAt(0, withAlpha(d ? accent.lighter(140) : accent, a));
        g.setColorAt(1, withAlpha(accent, a * 0.6));
        p->setBrush(g);
        p->setPen(QPen(withAlpha(d ? accent.lighter(150) : accent, sel ? 0.9 : 0.6), 1));
        p->drawRoundedRect(r, rad, rad);
        if (r.height() > 60) {   // icon view: light falls on the tile from above
            QRadialGradient l(QPointF(r.center().x(), r.top()), r.width() * 0.75);
            l.setColorAt(0, withAlpha(d ? accent.lighter(170) : Qt::white, d ? 0.30 : 0.55));
            l.setColorAt(1, withAlpha(accent, 0));
            p->setPen(Qt::NoPen);
            p->setBrush(l);
            p->drawRoundedRect(r.adjusted(1, 1, -1, -1), rad - 1, rad - 1);
        }
        p->restore();
    }
};

class Plugin : public QStylePlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "glass-style.json")
public:
    QStyle *create(const QString &key) override {
        if (key.compare(QLatin1String("ObsidianGlass"), Qt::CaseInsensitive) == 0)
            return new GlassStyle(true);
        if (key.compare(QLatin1String("ObsidianBreeze"), Qt::CaseInsensitive) == 0)
            return new GlassStyle(false);
        return nullptr;
    }
};
}
#include "glass-style.moc"
