/*
    Monochrome Plasma — Shared KConfig settings for Decoration & KCM
    Stored in ~/.config/monoplasmadecorc with defaults matching the MonoPlasma aesthetic.
*/
#pragma once

#include <KConfigGroup>
#include <KSharedConfig>
#include <kconfig_version.h>

#include <QColor>
#include <QString>
#include <QStringList>

namespace MonoPlasma
{

struct Config
{
    // Window appearance
    qreal cornerRadius = 11.5;
    bool showOutline = true;
    qreal outlineThickness = 1.2;
    int outlineGray = 182;        // 0..255 monochrome brightness
    int outlineOpacity = 80;      // 0..100 %
    bool matchHeaderColor = true;
    bool drawSeparator = false;

    // Titlebar & buttons
    int titleTopMargin = 13;
    int titleBottomMargin = 5;
    int titleLeftMargin = 15;
    int titleRightMargin = 10;
    int buttonDiameter = 14;
    int buttonSpacing = 9;
    bool unisonHovering = true;
    bool alwaysShowIcons = false;
    int inactiveButtonOpacity = 50; // 0..100 %

    // Window exceptions (comma-separated class substrings)
    QString hideTitleBarClasses = QStringLiteral("org.kde.konsole, kitty");

    QColor outlineColor() const
    {
        const int g = qBound(0, outlineGray, 255);
        const int a = qRound(qBound(0, outlineOpacity, 100) * 2.55);
        return QColor(g, g, g, a);
    }

    QStringList parsedHideClasses() const
    {
        QStringList out;
        for (const QString &part : hideTitleBarClasses.split(QLatin1Char(','), Qt::SkipEmptyParts)) {
            const QString trimmed = part.trimmed().toLower();
            if (!trimmed.isEmpty()) {
                out.append(trimmed);
            }
        }
        return out;
    }

    static Config load()
    {
        Config c;
        auto cfg = KSharedConfig::openConfig(QStringLiteral("monoplasmadecorc"));
        cfg->reparseConfiguration();
        const KConfigGroup g = cfg->group(QStringLiteral("General"));

        c.cornerRadius = g.readEntry("CornerRadius", c.cornerRadius);
        c.showOutline = g.readEntry("ShowOutline", c.showOutline);
        c.outlineThickness = g.readEntry("OutlineThickness", c.outlineThickness);
        c.outlineGray = g.readEntry("OutlineGray", c.outlineGray);
        c.outlineOpacity = g.readEntry("OutlineOpacity", c.outlineOpacity);
        c.matchHeaderColor = g.readEntry("MatchHeaderColor", c.matchHeaderColor);
        c.drawSeparator = g.readEntry("DrawSeparator", c.drawSeparator);

        c.titleTopMargin = g.readEntry("TitleTopMargin", c.titleTopMargin);
        c.titleBottomMargin = g.readEntry("TitleBottomMargin", c.titleBottomMargin);
        c.titleLeftMargin = g.readEntry("TitleLeftMargin", c.titleLeftMargin);
        c.titleRightMargin = g.readEntry("TitleRightMargin", c.titleRightMargin);
        c.buttonDiameter = g.readEntry("ButtonDiameter", c.buttonDiameter);
        c.buttonSpacing = g.readEntry("ButtonSpacing", c.buttonSpacing);
        c.unisonHovering = g.readEntry("UnisonHovering", c.unisonHovering);
        c.alwaysShowIcons = g.readEntry("AlwaysShowIcons", c.alwaysShowIcons);
        c.inactiveButtonOpacity = g.readEntry("InactiveButtonOpacity", c.inactiveButtonOpacity);

        c.hideTitleBarClasses = g.readEntry("HideTitleBarClasses", c.hideTitleBarClasses);
        return c;
    }

    void save() const
    {
        auto cfg = KSharedConfig::openConfig(QStringLiteral("monoplasmadecorc"));
        KConfigGroup g = cfg->group(QStringLiteral("General"));

        g.writeEntry("CornerRadius", cornerRadius);
        g.writeEntry("ShowOutline", showOutline);
        g.writeEntry("OutlineThickness", outlineThickness);
        g.writeEntry("OutlineGray", outlineGray);
        g.writeEntry("OutlineOpacity", outlineOpacity);
        g.writeEntry("MatchHeaderColor", matchHeaderColor);
        g.writeEntry("DrawSeparator", drawSeparator);

        g.writeEntry("TitleTopMargin", titleTopMargin);
        g.writeEntry("TitleBottomMargin", titleBottomMargin);
        g.writeEntry("TitleLeftMargin", titleLeftMargin);
        g.writeEntry("TitleRightMargin", titleRightMargin);
        g.writeEntry("ButtonDiameter", buttonDiameter);
        g.writeEntry("ButtonSpacing", buttonSpacing);
        g.writeEntry("UnisonHovering", unisonHovering);
        g.writeEntry("AlwaysShowIcons", alwaysShowIcons);
        g.writeEntry("InactiveButtonOpacity", inactiveButtonOpacity);

        g.writeEntry("HideTitleBarClasses", hideTitleBarClasses);
#if KCONFIG_VERSION >= QT_VERSION_CHECK(6, 33, 0)
        cfg->syncNow();
#else
        cfg->sync();
#endif
    }
};

} // namespace MonoPlasma
