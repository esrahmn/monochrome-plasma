/*
    Monochrome Plasma — Native KDecoration3 Window Decoration Buttons
    Exact monochrome circular traffic-light palette and bold Ark-style icons.
*/

#include "button.h"
#include "decoration.h"

#include <KDecoration3/DecoratedWindow>
#include <KDecoration3/DecorationSettings>

#include <QPainter>
#include <QPainterPath>

namespace MonoPlasma
{

Button::Button(KDecoration3::DecorationButtonType type, Decoration *decoration, QObject *parent)
    : KDecoration3::DecorationButton(type, decoration, parent)
{
    connect(this, &KDecoration3::DecorationButton::hoveredChanged, decoration, &Decoration::updateUnisonHover);
    connect(this, &KDecoration3::DecorationButton::pressedChanged, this, QOverload<>::of(&DecorationButton::update));
    connect(this, &KDecoration3::DecorationButton::checkedChanged, this, QOverload<>::of(&DecorationButton::update));
    connect(this, &KDecoration3::DecorationButton::enabledChanged, this, QOverload<>::of(&DecorationButton::update));
}

Button *Button::create(KDecoration3::DecorationButtonType type, KDecoration3::Decoration *decoration, QObject *parent)
{
    auto *mono = qobject_cast<Decoration *>(decoration);
    if (!mono) {
        return nullptr;
    }

    auto *btn = new Button(type, mono, parent);
    const qreal d = mono->config().buttonDiameter;
    btn->setGeometry(QRectF(0.0, 0.0, d, d));
    auto *w = mono->window();

    switch (type) {
    case KDecoration3::DecorationButtonType::Menu:
        btn->setVisible(true);
        break;
    case KDecoration3::DecorationButtonType::ApplicationMenu:
        btn->setVisible(w->hasApplicationMenu());
        QObject::connect(w, &KDecoration3::DecoratedWindow::hasApplicationMenuChanged, btn, &Button::setVisible);
        break;
    case KDecoration3::DecorationButtonType::OnAllDesktops:
        btn->setVisible(w->isOnAllDesktops() || mono->settings()->isOnAllDesktopsAvailable());
        break;
    case KDecoration3::DecorationButtonType::ContextHelp:
        btn->setVisible(w->providesContextHelp());
        QObject::connect(w, &KDecoration3::DecoratedWindow::providesContextHelpChanged, btn, &Button::setVisible);
        break;
    case KDecoration3::DecorationButtonType::Minimize:
        btn->setVisible(w->isMinimizeable());
        QObject::connect(w, &KDecoration3::DecoratedWindow::minimizeableChanged, btn, &Button::setVisible);
        break;
    case KDecoration3::DecorationButtonType::Maximize:
        btn->setVisible(w->isMaximizeable());
        QObject::connect(w, &KDecoration3::DecoratedWindow::maximizeableChanged, btn, &Button::setVisible);
        break;
    case KDecoration3::DecorationButtonType::Close:
        btn->setVisible(w->isCloseable());
        QObject::connect(w, &KDecoration3::DecoratedWindow::closeableChanged, btn, &Button::setVisible);
        break;
    case KDecoration3::DecorationButtonType::Shade:
        btn->setVisible(w->isShadeable());
        QObject::connect(w, &KDecoration3::DecoratedWindow::shadeableChanged, btn, &Button::setVisible);
        break;
    case KDecoration3::DecorationButtonType::KeepAbove:
    case KDecoration3::DecorationButtonType::KeepBelow:
        btn->setVisible(true);
        break;
    default:
        break;
    }

    return btn;
}

bool Button::isTrafficLightButton() const
{
    switch (type()) {
    case KDecoration3::DecorationButtonType::Minimize:
    case KDecoration3::DecorationButtonType::Maximize:
    case KDecoration3::DecorationButtonType::Close:
        return true;
    default:
        return false;
    }
}

QColor Button::backgroundColor(bool active, bool hovered, bool pressed) const
{
    QColor base;
    switch (type()) {
    case KDecoration3::DecorationButtonType::Close:
        if (pressed) {
            base = QColor(255, 255, 255);
        } else if (hovered) {
            base = QColor(226, 226, 226);
        } else {
            base = QColor(176, 176, 176);
        }
        break;

    case KDecoration3::DecorationButtonType::Minimize:
        if (pressed) {
            base = QColor(212, 212, 212);
        } else if (hovered) {
            base = QColor(184, 184, 184);
        } else {
            base = QColor(132, 132, 132);
        }
        break;

    case KDecoration3::DecorationButtonType::Maximize:
        if (pressed) {
            base = QColor(168, 168, 168);
        } else if (hovered) {
            base = QColor(142, 142, 142);
        } else {
            base = QColor(92, 92, 92);
        }
        break;

    default:
        if (pressed) {
            base = QColor(184, 184, 184);
        } else if (hovered || isChecked()) {
            base = QColor(140, 140, 140);
        } else {
            base = QColor(96, 96, 96);
        }
        break;
    }

    if (!active && !hovered && !pressed) {
        auto *mono = qobject_cast<Decoration *>(decoration());
        const qreal alpha = mono ? (qBound(10, mono->config().inactiveButtonOpacity, 100) / 100.0) : 0.50;
        base.setAlphaF(alpha);
    }
    return base;
}

QColor Button::iconColor(bool pressed) const
{
    return pressed ? QColor(0, 0, 0) : QColor(24, 24, 24);
}

void Button::paint(QPainter *painter, const QRectF &repaintArea)
{
    Q_UNUSED(repaintArea)

    auto *mono = qobject_cast<Decoration *>(decoration());
    if (!mono || !isVisible()) {
        return;
    }

    auto *w = mono->window();
    const bool active = w->isActive();
    const bool hovered = isHovered();
    const bool pressed = isPressed();
    const bool unison = isTrafficLightButton() && mono->isUnisonHovered();
    const bool showGlyph = mono->config().alwaysShowIcons || hovered || pressed || unison || (!isTrafficLightButton() && isChecked());

    painter->save();
    painter->setRenderHint(QPainter::Antialiasing, true);

    if (type() == KDecoration3::DecorationButtonType::Menu) {
        const QRectF r = geometry().adjusted(0, 0, 0, 0);
        const qreal sz = qMin(r.width(), r.height());
        const QRectF iconRect(r.center().x() - sz / 2.0, r.center().y() - sz / 2.0, sz, sz);
        w->icon().paint(painter, iconRect.toAlignedRect(), Qt::AlignCenter);
        painter->restore();
        return;
    }

    // Center a crisp 14px circle inside the button geometry
    const QRectF g = geometry();
    const qreal d = qMin(g.width(), g.height());
    const QRectF circle(g.center().x() - d / 2.0, g.center().y() - d / 2.0, d, d);

    const QColor fill = backgroundColor(active, hovered || unison, pressed);
    painter->setPen(Qt::NoPen);
    painter->setBrush(fill);
    painter->drawEllipse(circle);

    // Subtle crisp dark micro-outline on hover/press (matches Klassy OutlineHover/Press)
    if (hovered || pressed || unison) {
        painter->setPen(QPen(QColor(0, 0, 0, 20), 0.75));
        painter->setBrush(Qt::NoBrush);
        painter->drawEllipse(circle.adjusted(0.375, 0.375, -0.375, -0.375));
    }

    if (showGlyph) {
        drawIconGlyph(painter, circle, iconColor(pressed));
    }

    painter->restore();
}

void Button::drawIconGlyph(QPainter *painter, const QRectF &circle, const QColor &color) const
{
    const QPointF c = circle.center();
    const qreal r = circle.width() * 0.24;

    QPen pen(color, 1.55, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin);
    painter->setPen(pen);
    painter->setBrush(Qt::NoBrush);

    switch (type()) {
    case KDecoration3::DecorationButtonType::Close: {
        painter->drawLine(QPointF(c.x() - r, c.y() - r), QPointF(c.x() + r, c.y() + r));
        painter->drawLine(QPointF(c.x() + r, c.y() - r), QPointF(c.x() - r, c.y() + r));
        break;
    }

    case KDecoration3::DecorationButtonType::Minimize: {
        const qreal hw = circle.width() * 0.27;
        painter->drawLine(QPointF(c.x() - hw, c.y()), QPointF(c.x() + hw, c.y()));
        break;
    }

    case KDecoration3::DecorationButtonType::Maximize: {
        // Bold Ark/macOS diagonal arrows (outward for maximize, inward for restore)
        const qreal d = circle.width() * 0.25;
        const qreal arm = d * 0.85;
        if (isChecked()) {
            // Restore: inward opposing corners
            painter->drawLine(QPointF(c.x() - 0.8, c.y() - 0.8), QPointF(c.x() - 0.8 - arm, c.y() - 0.8));
            painter->drawLine(QPointF(c.x() - 0.8, c.y() - 0.8), QPointF(c.x() - 0.8, c.y() - 0.8 - arm));
            painter->drawLine(QPointF(c.x() + 0.8, c.y() + 0.8), QPointF(c.x() + 0.8 + arm, c.y() + 0.8));
            painter->drawLine(QPointF(c.x() + 0.8, c.y() + 0.8), QPointF(c.x() + 0.8, c.y() + 0.8 + arm));
        } else {
            // Maximize: top-right & bottom-left outward corners
            painter->drawLine(QPointF(c.x() + d, c.y() - d), QPointF(c.x() + d - arm, c.y() - d));
            painter->drawLine(QPointF(c.x() + d, c.y() - d), QPointF(c.x() + d, c.y() - d + arm));
            painter->drawLine(QPointF(c.x() - d, c.y() + d), QPointF(c.x() - d + arm, c.y() + d));
            painter->drawLine(QPointF(c.x() - d, c.y() + d), QPointF(c.x() - d, c.y() + d - arm));
        }
        break;
    }

    case KDecoration3::DecorationButtonType::ApplicationMenu: {
        const qreal hw = circle.width() * 0.24;
        const qreal dy = circle.width() * 0.17;
        painter->drawLine(QPointF(c.x() - hw, c.y() - dy), QPointF(c.x() + hw, c.y() - dy));
        painter->drawLine(QPointF(c.x() - hw, c.y()), QPointF(c.x() + hw, c.y()));
        painter->drawLine(QPointF(c.x() - hw, c.y() + dy), QPointF(c.x() + hw, c.y() + dy));
        break;
    }

    case KDecoration3::DecorationButtonType::OnAllDesktops: {
        painter->setPen(Qt::NoPen);
        painter->setBrush(color);
        painter->drawEllipse(c, 2.2, 2.2);
        break;
    }

    case KDecoration3::DecorationButtonType::KeepAbove: {
        painter->drawLine(QPointF(c.x() - r, c.y() + r * 0.4), QPointF(c.x(), c.y() - r * 0.6));
        painter->drawLine(QPointF(c.x(), c.y() - r * 0.6), QPointF(c.x() + r, c.y() + r * 0.4));
        break;
    }

    case KDecoration3::DecorationButtonType::KeepBelow: {
        painter->drawLine(QPointF(c.x() - r, c.y() - r * 0.4), QPointF(c.x(), c.y() + r * 0.6));
        painter->drawLine(QPointF(c.x(), c.y() + r * 0.6), QPointF(c.x() + r, c.y() - r * 0.4));
        break;
    }

    case KDecoration3::DecorationButtonType::Shade: {
        painter->drawLine(QPointF(c.x() - r, c.y() - r * 0.4), QPointF(c.x() + r, c.y() - r * 0.4));
        break;
    }

    case KDecoration3::DecorationButtonType::ContextHelp: {
        QFont f = painter->font();
        f.setPixelSize(qRound(circle.width() * 0.68));
        f.setBold(true);
        painter->setFont(f);
        painter->setPen(color);
        painter->drawText(circle, Qt::AlignCenter, QStringLiteral("?"));
        break;
    }

    default:
        break;
    }
}

} // namespace MonoPlasma
