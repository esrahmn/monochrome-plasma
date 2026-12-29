/*
    Monochrome Plasma — Native KDecoration3 Window Decoration Buttons
*/
#pragma once

#include <KDecoration3/DecorationButton>

namespace MonoPlasma
{

class Decoration;

class Button : public KDecoration3::DecorationButton
{
    Q_OBJECT

public:
    explicit Button(KDecoration3::DecorationButtonType type, Decoration *decoration, QObject *parent = nullptr);
    ~Button() override = default;

    static Button *create(KDecoration3::DecorationButtonType type, KDecoration3::Decoration *decoration, QObject *parent);

    void paint(QPainter *painter, const QRectF &repaintArea) override;

private:
    void drawIconGlyph(QPainter *painter, const QRectF &circleRect, const QColor &iconColor) const;
    QColor backgroundColor(bool active, bool hovered, bool pressed) const;
    QColor iconColor(bool pressed) const;
    bool isTrafficLightButton() const;
};

} // namespace MonoPlasma
