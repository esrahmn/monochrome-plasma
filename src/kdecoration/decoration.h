/*
    Monochrome Plasma — Native KDecoration3 Window Decoration
    Pixel-faithful monochrome window decoration with KCM-configurable settings.
*/
#pragma once

#include "config.h"

#include <KDecoration3/Decoration>
#include <KDecoration3/DecorationButtonGroup>

#include <QColor>
#include <QMarginsF>
#include <QRectF>
#include <QVariantList>

namespace MonoPlasma
{

class Decoration : public KDecoration3::Decoration
{
    Q_OBJECT

public:
    explicit Decoration(QObject *parent = nullptr, const QVariantList &args = QVariantList());
    ~Decoration() override = default;

    bool init() override;
    void paint(QPainter *painter, const QRectF &repaintArea) override;

    const Config &config() const { return m_config; }
    bool isUnisonHovered() const { return m_unisonHovered; }
    void updateUnisonHover();

    qreal titleBarHeight() const;
    QColor titleBarColor() const;
    QColor captionColor() const;
    bool isTitleBarHidden() const;
    bool isMaximizedFull() const;

protected:
    void hoverEnterEvent(QHoverEvent *event) override;
    void hoverMoveEvent(QHoverEvent *event) override;
    void hoverLeaveEvent(QHoverEvent *event) override;

private:
    void loadConfig();
    void createButtons();
    void updateButtonsGeometry();
    void updateBordersAndOutline();
    void updateBlurRegion();
    void recalculate();

    Config m_config;
    KDecoration3::DecorationButtonGroup *m_leftButtons = nullptr;
    KDecoration3::DecorationButtonGroup *m_rightButtons = nullptr;
    QRectF m_captionRect;
    bool m_unisonHovered = false;
    bool m_hideTitleBar = false;
};

} // namespace MonoPlasma
