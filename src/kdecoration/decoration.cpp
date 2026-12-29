/*
    Monochrome Plasma — Native KDecoration3 Window Decoration
    Pixel-faithful monochrome window decoration matching the MonoPlasma aesthetic,
    backed by ~/.config/monoplasmadecorc and editable via kcm_monoplasmadecoration.
*/

#include "decoration.h"
#include "button.h"

#include <KDecoration3/DecoratedWindow>
#include <KDecoration3/DecorationSettings>
#include <KDecoration3/ScaleHelpers>
#include <KPluginFactory>

#include <QFontMetricsF>
#include <QHoverEvent>
#include <QPainter>
#include <QPainterPath>

K_PLUGIN_FACTORY_WITH_JSON(
    MonoPlasmaDecorationFactory,
    "monoplasma.json",
    registerPlugin<MonoPlasma::Decoration>();
)

namespace MonoPlasma
{

namespace
{
constexpr qreal kResizeOnlyBorder = 5.0;
}

Decoration::Decoration(QObject *parent, const QVariantList &args)
    : KDecoration3::Decoration(parent, args)
{
}

void Decoration::loadConfig()
{
    m_config = Config::load();

    const QString wclass = window()->windowClass().toLower();
    m_hideTitleBar = (style() == KDecoration3::Style::Shadow);
    if (!m_hideTitleBar) {
        for (const QString &pattern : m_config.parsedHideClasses()) {
            if (wclass.contains(pattern)) {
                m_hideTitleBar = true;
                break;
            }
        }
    }
}

bool Decoration::init()
{
    auto *w = window();
    auto s = settings();

    loadConfig();
    createButtons();

    connect(w, &KDecoration3::DecoratedWindow::widthChanged, this, &Decoration::recalculate);
    connect(w, &KDecoration3::DecoratedWindow::heightChanged, this, &Decoration::recalculate);
    connect(w, &KDecoration3::DecoratedWindow::scaleChanged, this, &Decoration::recalculate);
    connect(w, &KDecoration3::DecoratedWindow::maximizedChanged, this, &Decoration::recalculate);
    connect(w, &KDecoration3::DecoratedWindow::adjacentScreenEdgesChanged, this, &Decoration::recalculate);
    connect(w, &KDecoration3::DecoratedWindow::shadedChanged, this, &Decoration::recalculate);
    connect(w, &KDecoration3::DecoratedWindow::activeChanged, this, [this]() {
        updateBordersAndOutline();
        update();
    });
    connect(w, &KDecoration3::DecoratedWindow::captionChanged, this, [this]() {
        update(titleBar());
    });
    connect(w, &KDecoration3::DecoratedWindow::paletteChanged, this, [this]() {
        update();
    });

    connect(s.get(), &KDecoration3::DecorationSettings::fontChanged, this, &Decoration::recalculate);
    connect(s.get(), &KDecoration3::DecorationSettings::decorationButtonsLeftChanged, this, &Decoration::recalculate);
    connect(s.get(), &KDecoration3::DecorationSettings::decorationButtonsRightChanged, this, &Decoration::recalculate);
    connect(s.get(), &KDecoration3::DecorationSettings::reconfigured, this, [this]() {
        loadConfig();
        delete m_leftButtons;
        m_leftButtons = nullptr;
        delete m_rightButtons;
        m_rightButtons = nullptr;
        createButtons();
        recalculate();
    });

    setShadow(nullptr);
    setOpaque(false);

    recalculate();
    return true;
}

bool Decoration::isTitleBarHidden() const
{
    return m_hideTitleBar || style() == KDecoration3::Style::Shadow;
}

bool Decoration::isMaximizedFull() const
{
    auto *w = window();
    if (w->isMaximized()) {
        return true;
    }
    const Qt::Edges edges = w->adjacentScreenEdges();
    return edges.testFlag(Qt::LeftEdge) && edges.testFlag(Qt::RightEdge)
        && edges.testFlag(Qt::TopEdge) && edges.testFlag(Qt::BottomEdge);
}

qreal Decoration::titleBarHeight() const
{
    if (isTitleBarHidden()) {
        return 0.0;
    }
    const qreal fontH = settings()->fontMetrics().height();
    const qreal contentH = qMax<qreal>(m_config.buttonDiameter, fontH);
    const qreal rawH = m_config.titleTopMargin + contentH + m_config.titleBottomMargin;
    const qreal scale = window()->scale() > 0.0 ? window()->scale() : 1.0;
    return KDecoration3::snapToPixelGrid(rawH, scale);
}

QColor Decoration::titleBarColor() const
{
    auto *w = window();
    const KDecoration3::ColorGroup cg = w->isActive() ? KDecoration3::ColorGroup::Active : KDecoration3::ColorGroup::Inactive;
    const QPalette::ColorGroup pg = w->isActive() ? QPalette::Active : QPalette::Inactive;

    if (m_config.matchHeaderColor) {
        QColor wmBg = w->color(cg, KDecoration3::ColorRole::TitleBar);
        if (wmBg.isValid() && wmBg.alpha() > 0) {
            return wmBg;
        }
        QColor appBg = w->color(pg, QPalette::Window);
        if (appBg.isValid() && appBg.alpha() > 0) {
            return appBg;
        }
    } else {
        QColor appBg = w->color(pg, QPalette::Window);
        if (appBg.isValid() && appBg.alpha() > 0) {
            return appBg;
        }
        QColor wmBg = w->color(cg, KDecoration3::ColorRole::TitleBar);
        if (wmBg.isValid() && wmBg.alpha() > 0) {
            return wmBg;
        }
    }
    return QColor(26, 26, 28);
}

QColor Decoration::captionColor() const
{
    auto *w = window();
    const KDecoration3::ColorGroup cg = w->isActive() ? KDecoration3::ColorGroup::Active : KDecoration3::ColorGroup::Inactive;
    QColor fg = w->color(cg, KDecoration3::ColorRole::Foreground);
    if (fg.isValid()) {
        return fg;
    }
    return w->isActive() ? QColor(255, 255, 255) : QColor(164, 164, 165);
}

void Decoration::createButtons()
{
    if (isTitleBarHidden()) {
        return;
    }

    m_leftButtons = new KDecoration3::DecorationButtonGroup(
        KDecoration3::DecorationButtonGroup::Position::Left,
        this,
        &Button::create
    );
    m_leftButtons->setSpacing(m_config.buttonSpacing);

    m_rightButtons = new KDecoration3::DecorationButtonGroup(
        KDecoration3::DecorationButtonGroup::Position::Right,
        this,
        &Button::create
    );
    m_rightButtons->setSpacing(m_config.buttonSpacing);

    connect(m_leftButtons, &KDecoration3::DecorationButtonGroup::geometryChanged, this, &Decoration::updateButtonsGeometry);
    connect(m_rightButtons, &KDecoration3::DecorationButtonGroup::geometryChanged, this, &Decoration::updateButtonsGeometry);
}

void Decoration::updateButtonsGeometry()
{
    if (isTitleBarHidden()) {
        setTitleBar(QRectF());
        m_captionRect = QRectF();
        return;
    }

    const qreal tbH = titleBarHeight();
    const qreal w = size().width();
    const qreal d = m_config.buttonDiameter;
    const qreal btnY = qRound(m_config.titleTopMargin + (tbH - m_config.titleTopMargin - m_config.titleBottomMargin - d) / 2.0);

    // Never overwrite button x/y here — DecorationButtonGroup owns horizontal layout!
    if (m_leftButtons) {
        m_leftButtons->setPos(QPointF(m_config.titleLeftMargin, btnY));
    }

    if (m_rightButtons) {
        const qreal rightW = m_rightButtons->geometry().width();
        m_rightButtons->setPos(QPointF(w - m_config.titleRightMargin - rightW, btnY));
    }

    const qreal leftEdge = (m_leftButtons && m_leftButtons->geometry().width() > 0.0)
        ? (m_leftButtons->geometry().right() + 10.0)
        : m_config.titleLeftMargin;
    const qreal rightEdge = (m_rightButtons && m_rightButtons->geometry().width() > 0.0)
        ? (m_rightButtons->geometry().left() - 10.0)
        : (w - m_config.titleRightMargin);

    const qreal captionH = tbH - m_config.titleTopMargin - m_config.titleBottomMargin;
    m_captionRect = QRectF(leftEdge, m_config.titleTopMargin, qMax<qreal>(0.0, rightEdge - leftEdge), captionH);
    setTitleBar(QRectF(0, 0, w, tbH));
}

void Decoration::updateBordersAndOutline()
{
    const bool maxed = isMaximizedFull();
    const qreal tbH = titleBarHeight();

    setBorders(QMarginsF(0.0, tbH, 0.0, 0.0));
    setResizeOnlyBorders(maxed ? QMarginsF() : QMarginsF(kResizeOnlyBorder, kResizeOnlyBorder, kResizeOnlyBorder, kResizeOnlyBorder));

    if (maxed) {
        setBorderRadius(KDecoration3::BorderRadius(0.0));
        setBorderOutline(KDecoration3::BorderOutline());
    } else {
        const KDecoration3::BorderRadius radius(m_config.cornerRadius);
        setBorderRadius(radius);
        if (m_config.showOutline && m_config.outlineThickness > 0.0 && m_config.outlineOpacity > 0) {
            setBorderOutline(KDecoration3::BorderOutline(m_config.outlineThickness, m_config.outlineColor(), radius));
        } else {
            setBorderOutline(KDecoration3::BorderOutline());
        }
    }
}

void Decoration::updateBlurRegion()
{
    if (isTitleBarHidden()) {
        setBlurRegion(QRegion());
        return;
    }

    const qreal w = size().width();
    const qreal tbH = titleBarHeight();
    if (w <= 0 || tbH <= 0) {
        setBlurRegion(QRegion());
        return;
    }

    if (isMaximizedFull() || m_config.cornerRadius <= 0.0) {
        setBlurRegion(QRegion(0, 0, qCeil(w), qCeil(tbH)));
        return;
    }

    QPainterPath path;
    const qreal r = qMin(m_config.cornerRadius, tbH);
    path.moveTo(0, tbH + 1.0);
    path.lineTo(0, r);
    path.arcTo(QRectF(0, 0, 2 * r, 2 * r), 180, -90);
    path.lineTo(w - r, 0);
    path.arcTo(QRectF(w - 2 * r, 0, 2 * r, 2 * r), 90, -90);
    path.lineTo(w, tbH + 1.0);
    path.closeSubpath();

    setBlurRegion(QRegion(path.toFillPolygon().toPolygon()));
}

void Decoration::recalculate()
{
    updateBordersAndOutline();
    updateButtonsGeometry();
    updateBlurRegion();
    update();
}

void Decoration::updateUnisonHover()
{
    bool anyHovered = false;
    if (m_config.unisonHovering) {
        auto checkGroup = [&anyHovered](KDecoration3::DecorationButtonGroup *group) {
            if (!group) return;
            for (auto *btn : group->buttons()) {
                const auto t = btn->type();
                if (t == KDecoration3::DecorationButtonType::Minimize
                    || t == KDecoration3::DecorationButtonType::Maximize
                    || t == KDecoration3::DecorationButtonType::Close) {
                    if (btn->isHovered() || btn->isPressed()) {
                        anyHovered = true;
                    }
                }
            }
        };
        checkGroup(m_leftButtons);
        checkGroup(m_rightButtons);
    }

    if (m_unisonHovered != anyHovered) {
        m_unisonHovered = anyHovered;
        update(titleBar());
    }
}

void Decoration::hoverEnterEvent(QHoverEvent *event)
{
    KDecoration3::Decoration::hoverEnterEvent(event);
    updateUnisonHover();
}

void Decoration::hoverMoveEvent(QHoverEvent *event)
{
    KDecoration3::Decoration::hoverMoveEvent(event);
    updateUnisonHover();
}

void Decoration::hoverLeaveEvent(QHoverEvent *event)
{
    KDecoration3::Decoration::hoverLeaveEvent(event);
    if (m_unisonHovered) {
        m_unisonHovered = false;
        update(titleBar());
    }
}

void Decoration::paint(QPainter *painter, const QRectF &repaintArea)
{
    if (isTitleBarHidden()) {
        return;
    }

    const qreal w = size().width();
    const qreal tbH = titleBarHeight();
    if (w <= 0 || tbH <= 0) {
        return;
    }

    painter->save();
    painter->setRenderHint(QPainter::Antialiasing, true);

    // Extend 1px past tbH at bottom (clipped by KWin) to prevent fractional-scale sub-pixel seam
    const QRectF tbRect(0, 0, w, tbH + 1.0);
    const QColor bg = titleBarColor();

    if (isMaximizedFull() || m_config.cornerRadius <= 0.0) {
        painter->fillRect(tbRect.intersected(repaintArea), bg);
    } else {
        QPainterPath path;
        const qreal r = qMin(m_config.cornerRadius, tbH);
        path.moveTo(0, tbH + 1.0);
        path.lineTo(0, r);
        path.arcTo(QRectF(0, 0, 2 * r, 2 * r), 180, -90);
        path.lineTo(w - r, 0);
        path.arcTo(QRectF(w - 2 * r, 0, 2 * r, 2 * r), 90, -90);
        path.lineTo(w, tbH + 1.0);
        path.closeSubpath();

        painter->setPen(Qt::NoPen);
        painter->setBrush(bg);
        painter->drawPath(path);
    }

    if (m_config.drawSeparator) {
        painter->setPen(QPen(QColor(255, 255, 255, 24), 1.0));
        painter->drawLine(QPointF(0, tbH - 0.5), QPointF(w, tbH - 0.5));
    }

    // Centered caption text (aligned vertically with buttons, elided cleanly between button groups)
    if (m_captionRect.width() > 4.0) {
        painter->setFont(settings()->font());
        painter->setPen(captionColor());

        const QString caption = window()->caption();
        const QFontMetricsF fm(settings()->font());
        const QString elided = fm.elidedText(caption, Qt::ElideMiddle, m_captionRect.width());

        const qreal textW = fm.horizontalAdvance(elided);
        const qreal idealLeft = (w - textW) / 2.0;
        QRectF drawRect = m_captionRect;
        if (idealLeft >= m_captionRect.left() && (idealLeft + textW) <= m_captionRect.right()) {
            drawRect = QRectF(0, m_captionRect.top(), w, m_captionRect.height());
        }
        painter->drawText(drawRect, Qt::AlignCenter | Qt::TextSingleLine, elided);
    }

    if (m_leftButtons) {
        m_leftButtons->paint(painter, repaintArea);
    }
    if (m_rightButtons) {
        m_rightButtons->paint(painter, repaintArea);
    }

    painter->restore();
}

} // namespace MonoPlasma

#include "decoration.moc"
