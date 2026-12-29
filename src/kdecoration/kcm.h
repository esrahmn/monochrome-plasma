/*
    Monochrome Plasma — KCM Configuration Dialog for Window Decoration
*/
#pragma once

#include <KCModule>

class QCheckBox;
class QDoubleSpinBox;
class QLineEdit;
class QSpinBox;

namespace MonoPlasma
{

class DecorationConfigModule : public KCModule
{
    Q_OBJECT

public:
    explicit DecorationConfigModule(QObject *parent, const KPluginMetaData &data);
    ~DecorationConfigModule() override = default;

    void load() override;
    void save() override;
    void defaults() override;

private:
    void applyToUi(const struct Config &cfg);
    Config readFromUi() const;
    void updateOutlineControls();

    QDoubleSpinBox *m_cornerRadius = nullptr;
    QCheckBox *m_showOutline = nullptr;
    QDoubleSpinBox *m_outlineThickness = nullptr;
    QSpinBox *m_outlineGray = nullptr;
    QSpinBox *m_outlineOpacity = nullptr;
    QCheckBox *m_matchHeaderColor = nullptr;
    QCheckBox *m_drawSeparator = nullptr;

    QSpinBox *m_titleTopMargin = nullptr;
    QSpinBox *m_titleBottomMargin = nullptr;
    QSpinBox *m_buttonDiameter = nullptr;
    QSpinBox *m_buttonSpacing = nullptr;
    QCheckBox *m_unisonHovering = nullptr;
    QCheckBox *m_alwaysShowIcons = nullptr;
    QSpinBox *m_inactiveButtonOpacity = nullptr;

    QLineEdit *m_hideTitleBarClasses = nullptr;
    bool m_loading = false;
};

} // namespace MonoPlasma
