/*
    Monochrome Plasma — Tabbed KCM Configuration Dialog for Window Decoration
    Clean 3-tab layout matching KDE Breeze/Klassy style:
      1. General
      2. Outline & Buttons
      3. Window-Specific Overrides
*/

#include "kcm.h"
#include "config.h"

#include <KPluginFactory>

#include <QCheckBox>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDoubleSpinBox>
#include <QFormLayout>
#include <QLabel>
#include <QLineEdit>
#include <QSpinBox>
#include <QTabBar>
#include <QTabWidget>
#include <QVBoxLayout>

K_PLUGIN_FACTORY_WITH_JSON(
    MonoPlasmaDecorationKcmFactory,
    "kcm_monoplasmadecoration.json",
    registerPlugin<MonoPlasma::DecorationConfigModule>();
)

namespace MonoPlasma
{

DecorationConfigModule::DecorationConfigModule(QObject *parent, const KPluginMetaData &data)
    : KCModule(qobject_cast<QWidget *>(parent), data)
{
    auto *rootLayout = new QVBoxLayout(widget());
    rootLayout->setContentsMargins(0, 0, 0, 0);

    auto *tabs = new QTabWidget(widget());
    tabs->setDocumentMode(true);
    tabs->tabBar()->setExpanding(true);

    // =========================================================================
    // Tab 1: General
    // =========================================================================
    auto *generalTab = new QWidget(tabs);
    auto *generalForm = new QFormLayout(generalTab);
    generalForm->setContentsMargins(16, 18, 16, 16);
    generalForm->setSpacing(10);
    generalForm->setLabelAlignment(Qt::AlignRight | Qt::AlignVCenter);
    generalForm->setFormAlignment(Qt::AlignHCenter | Qt::AlignTop);

    m_cornerRadius = new QDoubleSpinBox(generalTab);
    m_cornerRadius->setRange(0.0, 24.0);
    m_cornerRadius->setSingleStep(0.5);
    m_cornerRadius->setDecimals(1);
    m_cornerRadius->setSuffix(QStringLiteral(" px"));
    m_cornerRadius->setMinimumWidth(120);
    generalForm->addRow(QStringLiteral("Corner radius:"), m_cornerRadius);

    m_titleTopMargin = new QSpinBox(generalTab);
    m_titleTopMargin->setRange(2, 32);
    m_titleTopMargin->setSuffix(QStringLiteral(" px"));
    m_titleTopMargin->setMinimumWidth(120);
    generalForm->addRow(QStringLiteral("Titlebar top margin:"), m_titleTopMargin);

    m_titleBottomMargin = new QSpinBox(generalTab);
    m_titleBottomMargin->setRange(2, 32);
    m_titleBottomMargin->setSuffix(QStringLiteral(" px"));
    m_titleBottomMargin->setMinimumWidth(120);
    generalForm->addRow(QStringLiteral("Titlebar bottom margin:"), m_titleBottomMargin);

    m_matchHeaderColor = new QCheckBox(QStringLiteral("Match titlebar to Kirigami/Darkly header color"), generalTab);
    generalForm->addRow(QString(), m_matchHeaderColor);

    m_drawSeparator = new QCheckBox(QStringLiteral("Draw hairline separator below titlebar"), generalTab);
    generalForm->addRow(QString(), m_drawSeparator);

    tabs->addTab(generalTab, QStringLiteral("General"));

    // =========================================================================
    // Tab 2: Outline & Buttons
    // =========================================================================
    auto *styleTab = new QWidget(tabs);
    auto *styleForm = new QFormLayout(styleTab);
    styleForm->setContentsMargins(16, 18, 16, 16);
    styleForm->setSpacing(10);
    styleForm->setLabelAlignment(Qt::AlignRight | Qt::AlignVCenter);
    styleForm->setFormAlignment(Qt::AlignHCenter | Qt::AlignTop);

    m_showOutline = new QCheckBox(QStringLiteral("Draw monochrome outline around windows"), styleTab);
    styleForm->addRow(QStringLiteral("Outline:"), m_showOutline);

    m_outlineThickness = new QDoubleSpinBox(styleTab);
    m_outlineThickness->setRange(0.5, 4.0);
    m_outlineThickness->setSingleStep(0.1);
    m_outlineThickness->setDecimals(1);
    m_outlineThickness->setSuffix(QStringLiteral(" px"));
    m_outlineThickness->setMinimumWidth(120);
    styleForm->addRow(QStringLiteral("Outline thickness:"), m_outlineThickness);

    m_outlineGray = new QSpinBox(styleTab);
    m_outlineGray->setRange(0, 255);
    m_outlineGray->setSuffix(QStringLiteral(" / 255"));
    m_outlineGray->setMinimumWidth(120);
    styleForm->addRow(QStringLiteral("Outline brightness:"), m_outlineGray);

    m_outlineOpacity = new QSpinBox(styleTab);
    m_outlineOpacity->setRange(0, 100);
    m_outlineOpacity->setSuffix(QStringLiteral(" %"));
    m_outlineOpacity->setMinimumWidth(120);
    styleForm->addRow(QStringLiteral("Outline opacity:"), m_outlineOpacity);

    m_buttonDiameter = new QSpinBox(styleTab);
    m_buttonDiameter->setRange(10, 22);
    m_buttonDiameter->setSuffix(QStringLiteral(" px"));
    m_buttonDiameter->setMinimumWidth(120);
    styleForm->addRow(QStringLiteral("Button diameter:"), m_buttonDiameter);

    m_buttonSpacing = new QSpinBox(styleTab);
    m_buttonSpacing->setRange(2, 24);
    m_buttonSpacing->setSuffix(QStringLiteral(" px"));
    m_buttonSpacing->setMinimumWidth(120);
    styleForm->addRow(QStringLiteral("Button spacing:"), m_buttonSpacing);

    m_inactiveButtonOpacity = new QSpinBox(styleTab);
    m_inactiveButtonOpacity->setRange(10, 100);
    m_inactiveButtonOpacity->setSuffix(QStringLiteral(" %"));
    m_inactiveButtonOpacity->setMinimumWidth(120);
    styleForm->addRow(QStringLiteral("Inactive button opacity:"), m_inactiveButtonOpacity);

    m_unisonHovering = new QCheckBox(QStringLiteral("Unison hover (reveal all 3 button glyphs together)"), styleTab);
    styleForm->addRow(QString(), m_unisonHovering);

    m_alwaysShowIcons = new QCheckBox(QStringLiteral("Always show glyphs inside buttons"), styleTab);
    styleForm->addRow(QString(), m_alwaysShowIcons);

    tabs->addTab(styleTab, QStringLiteral("Outline && Buttons"));

    // =========================================================================
    // Tab 3: Window-Specific Overrides
    // =========================================================================
    auto *excTab = new QWidget(tabs);
    auto *excForm = new QFormLayout(excTab);
    excForm->setContentsMargins(16, 18, 16, 16);
    excForm->setSpacing(10);
    excForm->setLabelAlignment(Qt::AlignRight | Qt::AlignVCenter);
    excForm->setFormAlignment(Qt::AlignHCenter | Qt::AlignTop);

    m_hideTitleBarClasses = new QLineEdit(excTab);
    m_hideTitleBarClasses->setMinimumWidth(280);
    m_hideTitleBarClasses->setPlaceholderText(QStringLiteral("org.kde.konsole, kitty"));
    excForm->addRow(QStringLiteral("Hide titlebar for:"), m_hideTitleBarClasses);

    auto *hint = new QLabel(
        QStringLiteral("Comma-separated window class names (case-insensitive substring match). Matching windows keep their rounded corners and monochrome outline without a titlebar."),
        excTab
    );
    hint->setWordWrap(true);
    hint->setMaximumWidth(340);
    hint->setEnabled(false);
    excForm->addRow(QString(), hint);

    tabs->addTab(excTab, QStringLiteral("Window-Specific Overrides"));

    rootLayout->addWidget(tabs);

    auto onChanged = [this]() {
        if (!m_loading) {
            markAsChanged();
        }
    };

    connect(m_cornerRadius, &QDoubleSpinBox::valueChanged, this, onChanged);
    connect(m_showOutline, &QCheckBox::toggled, this, [this, onChanged]() {
        updateOutlineControls();
        onChanged();
    });
    connect(m_outlineThickness, &QDoubleSpinBox::valueChanged, this, onChanged);
    connect(m_outlineGray, &QSpinBox::valueChanged, this, onChanged);
    connect(m_outlineOpacity, &QSpinBox::valueChanged, this, onChanged);
    connect(m_matchHeaderColor, &QCheckBox::toggled, this, onChanged);
    connect(m_drawSeparator, &QCheckBox::toggled, this, onChanged);

    connect(m_titleTopMargin, &QSpinBox::valueChanged, this, onChanged);
    connect(m_titleBottomMargin, &QSpinBox::valueChanged, this, onChanged);
    connect(m_buttonDiameter, &QSpinBox::valueChanged, this, onChanged);
    connect(m_buttonSpacing, &QSpinBox::valueChanged, this, onChanged);
    connect(m_inactiveButtonOpacity, &QSpinBox::valueChanged, this, onChanged);
    connect(m_unisonHovering, &QCheckBox::toggled, this, onChanged);
    connect(m_alwaysShowIcons, &QCheckBox::toggled, this, onChanged);
    connect(m_hideTitleBarClasses, &QLineEdit::textChanged, this, onChanged);
}

void DecorationConfigModule::updateOutlineControls()
{
    const bool en = m_showOutline->isChecked();
    m_outlineThickness->setEnabled(en);
    m_outlineGray->setEnabled(en);
    m_outlineOpacity->setEnabled(en);
}

void DecorationConfigModule::applyToUi(const Config &c)
{
    m_loading = true;
    m_cornerRadius->setValue(c.cornerRadius);
    m_showOutline->setChecked(c.showOutline);
    m_outlineThickness->setValue(c.outlineThickness);
    m_outlineGray->setValue(c.outlineGray);
    m_outlineOpacity->setValue(c.outlineOpacity);
    m_matchHeaderColor->setChecked(c.matchHeaderColor);
    m_drawSeparator->setChecked(c.drawSeparator);

    m_titleTopMargin->setValue(c.titleTopMargin);
    m_titleBottomMargin->setValue(c.titleBottomMargin);
    m_buttonDiameter->setValue(c.buttonDiameter);
    m_buttonSpacing->setValue(c.buttonSpacing);
    m_inactiveButtonOpacity->setValue(c.inactiveButtonOpacity);
    m_unisonHovering->setChecked(c.unisonHovering);
    m_alwaysShowIcons->setChecked(c.alwaysShowIcons);
    m_hideTitleBarClasses->setText(c.hideTitleBarClasses);

    updateOutlineControls();
    m_loading = false;
}

Config DecorationConfigModule::readFromUi() const
{
    Config c;
    c.cornerRadius = m_cornerRadius->value();
    c.showOutline = m_showOutline->isChecked();
    c.outlineThickness = m_outlineThickness->value();
    c.outlineGray = m_outlineGray->value();
    c.outlineOpacity = m_outlineOpacity->value();
    c.matchHeaderColor = m_matchHeaderColor->isChecked();
    c.drawSeparator = m_drawSeparator->isChecked();

    c.titleTopMargin = m_titleTopMargin->value();
    c.titleBottomMargin = m_titleBottomMargin->value();
    c.buttonDiameter = m_buttonDiameter->value();
    c.buttonSpacing = m_buttonSpacing->value();
    c.inactiveButtonOpacity = m_inactiveButtonOpacity->value();
    c.unisonHovering = m_unisonHovering->isChecked();
    c.alwaysShowIcons = m_alwaysShowIcons->isChecked();
    c.hideTitleBarClasses = m_hideTitleBarClasses->text();
    return c;
}

void DecorationConfigModule::load()
{
    applyToUi(Config::load());
    setNeedsSave(false);
}

void DecorationConfigModule::save()
{
    readFromUi().save();
    setNeedsSave(false);

    auto msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.kde.KWin"),
        QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"),
        QStringLiteral("reconfigure")
    );
    QDBusConnection::sessionBus().send(msg);
}

void DecorationConfigModule::defaults()
{
    applyToUi(Config{});
    markAsChanged();
}

} // namespace MonoPlasma

#include "kcm.moc"
