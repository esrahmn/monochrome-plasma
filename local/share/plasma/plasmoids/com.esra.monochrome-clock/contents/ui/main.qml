/*
    Monochrome Plasma - Minimal Digital Clock & Calendar Sheet
    Pure native KDE Plasma 6.8 glass & org.kde.plasma.clock backend.
    Unified borderless sheet (zero nested card boxes), dark translucent grey
    active highlights, zero decorative status dots, system Inter typography.
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.clock as PlasmaClock

PlasmoidItem {
    id: root

    toolTipMainText: ""
    toolTipSubText: ""

    // Configuration
    readonly property bool cfgUse24h: Plasmoid.configuration.use24hFormat !== false
    readonly property bool cfgShowSecondsBar: Plasmoid.configuration.showSecondsBar === true
    readonly property bool cfgShowDateBar: Plasmoid.configuration.showDateBar === true
    readonly property int cfgBarFontSize: Plasmoid.configuration.barFontSize !== undefined ? Plasmoid.configuration.barFontSize : 13

    readonly property int cfgPopupWidth: Plasmoid.configuration.popupWidth !== undefined ? Plasmoid.configuration.popupWidth : 380
    readonly property bool cfgShowSecondsPopup: Plasmoid.configuration.showSecondsPopup !== false
    readonly property bool cfgShowTimeZone: Plasmoid.configuration.showTimeZone !== false
    readonly property bool cfgShowWeekNumbers: Plasmoid.configuration.showWeekNumbers === true
    readonly property int cfgFirstDayOfWeek: Plasmoid.configuration.firstDayOfWeek !== undefined ? Plasmoid.configuration.firstDayOfWeek : -1
    readonly property real cfgActiveFillOpacity: (Plasmoid.configuration.activeFillOpacity !== undefined ? Plasmoid.configuration.activeFillOpacity : 19) / 100.0

    // System Inter typography
    readonly property string uiFont: "Inter"
    readonly property string regularUiFont: "Inter"

    // Native Plasma 6.8 system clock backend
    PlasmaClock.Clock {
        id: clock
        trackSeconds: root.cfgShowSecondsBar || (root.expanded && root.cfgShowSecondsPopup)
    }

    // Calendar navigation state
    property int viewYear: clock.dateTime.getFullYear()
    property int viewMonth: clock.dateTime.getMonth()
    property int selectedYear: clock.dateTime.getFullYear()
    property int selectedMonth: clock.dateTime.getMonth()
    property int selectedDay: clock.dateTime.getDate()

    readonly property int todayYear: clock.dateTime.getFullYear()
    readonly property int todayMonth: clock.dateTime.getMonth()
    readonly property int todayDay: clock.dateTime.getDate()

    readonly property bool viewingCurrentMonth: viewYear === todayYear && viewMonth === todayMonth

    readonly property int resolvedFirstDay: {
        if (cfgFirstDayOfWeek === 0 || cfgFirstDayOfWeek === 1) {
            return cfgFirstDayOfWeek;
        }
        return Qt.locale().firstDayOfWeek === 7 ? 0 : 1;
    }

    function pad2(n) {
        return n < 10 ? ("0" + n) : String(n);
    }

    function formatMainTime(dt, includeSeconds) {
        if (!dt) return "";
        let h = dt.getHours();
        const m = pad2(dt.getMinutes());
        const s = pad2(dt.getSeconds());
        if (root.cfgUse24h) {
            return includeSeconds ? (pad2(h) + ":" + m + ":" + s) : (pad2(h) + ":" + m);
        }
        const suffix = h >= 12 ? " PM" : " AM";
        h = h % 12;
        if (h === 0) h = 12;
        return includeSeconds ? (h + ":" + m + ":" + s + suffix) : (h + ":" + m + suffix);
    }

    function formatHourMin(dt) {
        if (!dt) return "";
        let h = dt.getHours();
        const m = pad2(dt.getMinutes());
        if (root.cfgUse24h) {
            return pad2(h) + ":" + m;
        }
        h = h % 12;
        if (h === 0) h = 12;
        return h + ":" + m;
    }

    function formatAmPm(dt) {
        if (!dt || root.cfgUse24h) return "";
        return dt.getHours() >= 12 ? "PM" : "AM";
    }

    function formatShortDate(dt) {
        if (!dt) return "";
        return Qt.formatDate(dt, "ddd d MMM");
    }

    function formatFullDate(dt) {
        if (!dt) return "";
        return Qt.formatDate(dt, "dddd, d MMMM yyyy");
    }

    function monthTitle(year, month) {
        return Qt.formatDate(new Date(year, month, 1), "MMMM yyyy");
    }

    function monthIndex(year, month) {
        return year * 12 + month;
    }

    function goToMonth(year, month, style) {
        const oldIdx = root.monthIndex(root.viewYear, root.viewMonth);
        const newIdx = root.monthIndex(year, month);
        if (oldIdx === newIdx) return;
        const dir = newIdx >= oldIdx ? 1 : -1;
        root.viewYear = year;
        root.viewMonth = month;
        if (root.fullRepresentationItem && root.fullRepresentationItem.animateCalendar) {
            root.fullRepresentationItem.animateCalendar(style || "month", dir);
        }
    }

    function stepMonth(delta) {
        let m = viewMonth + delta;
        let y = viewYear;
        while (m < 0) {
            m += 12;
            y -= 1;
        }
        while (m > 11) {
            m -= 12;
            y += 1;
        }
        root.goToMonth(y, m, "month");
    }

    function jumpToToday() {
        root.goToMonth(root.todayYear, root.todayMonth, "today");
        selectedYear = todayYear;
        selectedMonth = todayMonth;
        selectedDay = todayDay;
    }

    function isoWeekNumber(year, month, day) {
        const d = new Date(Date.UTC(year, month, day));
        const dayNum = d.getUTCDay() || 7;
        d.setUTCDate(d.getUTCDate() + 4 - dayNum);
        const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
        return Math.ceil((((d - yearStart) / 86400000) + 1) / 7);
    }

    readonly property var weekdayLabels: resolvedFirstDay === 1
        ? ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
        : ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]

    readonly property var calendarCells: {
        const first = new Date(viewYear, viewMonth, 1);
        const startDow = first.getDay();
        const offset = (startDow - resolvedFirstDay + 7) % 7;
        const cells = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(viewYear, viewMonth, 1 - offset + i);
            cells.push({
                year: d.getFullYear(),
                month: d.getMonth(),
                day: d.getDate(),
                inMonth: d.getMonth() === viewMonth
            });
        }
        return cells;
    }

    readonly property var weekNumbers: {
        const weeks = [];
        for (let r = 0; r < 6; r++) {
            const cell = calendarCells[r * 7];
            weeks.push(isoWeekNumber(cell.year, cell.month, cell.day));
        }
        return weeks;
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground
    preferredRepresentation: compactRepresentation

    onExpandedChanged: {
        if (root.expanded) {
            root.jumpToToday();
        }
    }

    // =========================================================================
    // Compact Representation - Crisp Top Bar Monochrome Clock
    // =========================================================================
    compactRepresentation: Item {
        id: compactRoot

        readonly property int pillH: Math.min(Math.max(22, height - 2), 28)

        Layout.minimumWidth: clockRow.implicitWidth + 14
        Layout.preferredWidth: clockRow.implicitWidth + 14
        Layout.maximumWidth: clockRow.implicitWidth + 14
        Layout.fillHeight: true

        Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: compactRoot.pillH
            radius: 7
            color: compactHover.hovered || root.expanded
                ? Qt.rgba(1, 1, 1, 0.08)
                : "transparent"

            Behavior on color { ColorAnimation { duration: 110 } }
        }

        RowLayout {
            id: clockRow
            anchors.centerIn: parent
            spacing: 7

            Text {
                visible: root.cfgShowDateBar
                text: root.formatShortDate(clock.dateTime)
                textFormat: Text.PlainText
                font.family: root.regularUiFont
                font.pixelSize: Math.max(10, root.cfgBarFontSize - 1)
                color: Qt.rgba(1, 1, 1, 0.70)
            }

            Text {
                text: root.formatMainTime(clock.dateTime, root.cfgShowSecondsBar)
                textFormat: Text.PlainText
                font.family: root.uiFont
                font.pixelSize: root.cfgBarFontSize
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
                color: "#ffffff"
            }
        }

        HoverHandler { id: compactHover }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }

    // =========================================================================
    // Full Representation - Unified Borderless Monochrome Glass Sheet
    // =========================================================================
    fullRepresentation: Item {
        id: fullRoot

        ParallelAnimation {
            id: calendarTransitionAnim
            NumberAnimation { target: calendarGridArea; property: "slideX"; to: 0; duration: 190; easing.type: Easing.OutCubic }
            NumberAnimation { target: calendarGridArea; property: "slideOpacity"; to: 1; duration: 170; easing.type: Easing.OutCubic }
            NumberAnimation { target: calendarGridArea; property: "slideScale"; to: 1; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: monthTitleText; property: "slideX"; to: 0; duration: 190; easing.type: Easing.OutCubic }
        }

        function animateCalendar(style, dir) {
            if (!calendarGridArea || !monthTitleText) return;
            calendarTransitionAnim.stop();
            if (style === "today") {
                calendarGridArea.slideX = 0;
                calendarGridArea.slideScale = 0.985;
                calendarGridArea.slideOpacity = 0.4;
                monthTitleText.slideX = 0;
            } else {
                calendarGridArea.slideX = dir >= 0 ? 18 : -18;
                calendarGridArea.slideScale = 1;
                calendarGridArea.slideOpacity = 0.35;
                monthTitleText.slideX = dir >= 0 ? -8 : 8;
            }
            calendarTransitionAnim.restart();
        }

        Layout.minimumWidth: Math.max(330, root.cfgPopupWidth - 20)
        Layout.preferredWidth: root.cfgPopupWidth
        Layout.maximumWidth: root.cfgPopupWidth + 40
        Layout.minimumHeight: mainCol.implicitHeight + 32
        Layout.preferredHeight: mainCol.implicitHeight + 32
        Layout.maximumHeight: mainCol.implicitHeight + 36

        component GlassCircleBtn: Item {
            id: cBtn
            property string iconName: ""
            property int boxSize: 28
            signal clicked()

            Layout.preferredWidth: boxSize
            Layout.preferredHeight: boxSize
            scale: cPress.pressed ? 0.9 : (cHover.hovered ? 1.06 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: cHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: cHover.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                Behavior on color { ColorAnimation { duration: 100 } }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.min(14, cBtn.boxSize - 12)
                height: width
                source: cBtn.iconName
                isMask: true
                color: cHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
            }

            HoverHandler { id: cHover }
            MouseArea {
                id: cPress
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: cBtn.clicked()
            }
        }

        ColumnLayout {
            id: mainCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            anchors.topMargin: 16
            anchors.bottomMargin: 16
            spacing: 14

            // 1. Live Clock & Date Header (directly on Plasma glass, no inner box)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Row {
                        spacing: 2

                        Text {
                            id: mainTimeText
                            text: root.formatHourMin(clock.dateTime)
                            textFormat: Text.PlainText
                            font.family: root.uiFont
                            font.pixelSize: 34
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            color: "#ffffff"
                        }

                        Text {
                            visible: root.cfgShowSecondsPopup
                            anchors.baseline: mainTimeText.baseline
                            text: ":" + root.pad2(clock.dateTime.getSeconds())
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: 18
                            font.features: ({ "tnum": 1 })
                            color: Qt.rgba(1, 1, 1, 0.56)
                        }

                        Text {
                            visible: !root.cfgUse24h
                            anchors.baseline: mainTimeText.baseline
                            leftPadding: 5
                            text: root.formatAmPm(clock.dateTime)
                            textFormat: Text.PlainText
                            font.family: root.uiFont
                            font.pixelSize: 13
                            color: Qt.rgba(1, 1, 1, 0.72)
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        visible: root.cfgShowTimeZone && (clock.timeZoneCode || "").length > 0
                        Layout.alignment: Qt.AlignVCenter
                        text: clock.timeZoneCode || ""
                        textFormat: Text.PlainText
                        font.family: root.regularUiFont
                        font.pixelSize: 11
                        color: Qt.rgba(1, 1, 1, 0.56)
                    }

                    GlassCircleBtn {
                        Layout.alignment: Qt.AlignVCenter
                        boxSize: 28
                        iconName: "configure"
                        onClicked: {
                            root.expanded = false;
                            KCM.KCMLauncher.openSystemSettings("kcm_clock");
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.formatFullDate(clock.dateTime)
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: root.regularUiFont
                    font.pixelSize: 12
                    color: Qt.rgba(1, 1, 1, 0.68)
                }
            }

            // Single quiet hairline separator
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // 2. Full-Width Interactive Calendar (directly on Plasma glass)
            Item {
                Layout.fillWidth: true
                implicitHeight: calCol.implicitHeight

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    onWheel: (wheel) => {
                        root.stepMonth(wheel.angleDelta.y > 0 ? -1 : 1);
                    }
                }

                ColumnLayout {
                    id: calCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 10

                    // Month Header + Navigation
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            id: monthTitleText
                            Layout.fillWidth: true
                            property real slideX: 0
                            transform: Translate { x: monthTitleText.slideX }
                            text: root.monthTitle(root.viewYear, root.viewMonth)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: root.uiFont
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: Qt.rgba(1, 1, 1, 0.94)
                        }

                        Item {
                            visible: !root.viewingCurrentMonth || opacity > 0.01
                            opacity: root.viewingCurrentMonth ? 0 : 1
                            scale: (root.viewingCurrentMonth ? 0.9 : 1.0) * (todayPress.pressed ? 0.95 : 1.0)
                            transformOrigin: Item.Center
                            implicitWidth: todayTxt.implicitWidth + 16
                            implicitHeight: 26
                            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                            Rectangle {
                                anchors.fill: parent
                                radius: 13
                                color: todayHover.hovered
                                    ? Qt.rgba(1, 1, 1, Math.min(0.36, root.cfgActiveFillOpacity + 0.04))
                                    : Qt.rgba(1, 1, 1, root.cfgActiveFillOpacity * 0.75)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, Math.min(0.40, root.cfgActiveFillOpacity + 0.08))
                                Behavior on color { ColorAnimation { duration: 110 } }
                                Behavior on border.color { ColorAnimation { duration: 110 } }
                            }

                            Text {
                                id: todayTxt
                                anchors.centerIn: parent
                                text: "Today"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 11
                                color: "#ffffff"
                            }

                            HoverHandler { id: todayHover }
                            MouseArea {
                                id: todayPress
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.jumpToToday()
                            }
                        }

                        GlassCircleBtn {
                            boxSize: 28
                            iconName: "go-previous"
                            onClicked: root.stepMonth(-1)
                        }

                        GlassCircleBtn {
                            boxSize: 28
                            iconName: "go-next"
                            onClicked: root.stepMonth(1)
                        }
                    }

                    // Weekday Names + Optional Week Column
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Item {
                            visible: root.cfgShowWeekNumbers
                            Layout.preferredWidth: 24
                            implicitHeight: 20
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 7
                            columnSpacing: 4

                            Repeater {
                                model: root.weekdayLabels
                                delegate: Text {
                                    required property string modelData
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData
                                    textFormat: Text.PlainText
                                    font.family: root.regularUiFont
                                    font.pixelSize: 11
                                    color: Qt.rgba(1, 1, 1, 0.46)
                                }
                            }
                        }
                    }

                    // Calendar Days Grid (6 rows x 7 cols, generous 36px cells)
                    RowLayout {
                        id: calendarGridArea
                        property real slideX: 0
                        property real slideOpacity: 1
                        property real slideScale: 1
                        Layout.fillWidth: true
                        spacing: 4
                        transformOrigin: Item.Center
                        transform: Translate { x: calendarGridArea.slideX }
                        opacity: calendarGridArea.slideOpacity
                        scale: calendarGridArea.slideScale

                        ColumnLayout {
                            visible: root.cfgShowWeekNumbers
                            Layout.preferredWidth: 24
                            spacing: 4

                            Repeater {
                                model: root.weekNumbers
                                delegate: Item {
                                    required property int modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 36

                                    Text {
                                        anchors.centerIn: parent
                                        text: String(modelData)
                                        textFormat: Text.PlainText
                                        font.family: root.regularUiFont
                                        font.pixelSize: 10
                                        font.features: ({ "tnum": 1 })
                                        color: Qt.rgba(1, 1, 1, 0.36)
                                    }
                                }
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 7
                            columnSpacing: 4
                            rowSpacing: 4

                            Repeater {
                                model: root.calendarCells
                                delegate: Item {
                                    required property var modelData
                                    readonly property bool isToday: modelData.year === root.todayYear
                                        && modelData.month === root.todayMonth
                                        && modelData.day === root.todayDay
                                    readonly property bool isSelected: modelData.year === root.selectedYear
                                        && modelData.month === root.selectedMonth
                                        && modelData.day === root.selectedDay

                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    transformOrigin: Item.Center
                                    scale: dayPress.pressed ? 0.92 : (isSelected ? 1.04 : (dayHover.hovered ? 1.05 : 1.0))
                                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: Math.min(parent.width, 36)
                                        height: 36
                                        radius: 11
                                        color: {
                                            if (isToday) {
                                                return dayHover.hovered
                                                    ? Qt.rgba(1, 1, 1, Math.min(0.40, root.cfgActiveFillOpacity + 0.05))
                                                    : Qt.rgba(1, 1, 1, root.cfgActiveFillOpacity);
                                            }
                                            if (isSelected) {
                                                return Qt.rgba(1, 1, 1, 0.11);
                                            }
                                            return dayHover.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent";
                                        }
                                        border.width: (isToday || isSelected) ? 1 : 0
                                        border.color: isToday
                                            ? Qt.rgba(1, 1, 1, Math.min(0.46, root.cfgActiveFillOpacity + 0.13))
                                            : Qt.rgba(1, 1, 1, 0.22)

                                        Behavior on color { ColorAnimation { duration: 100 } }
                                        Behavior on border.color { ColorAnimation { duration: 110 } }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: String(modelData.day)
                                        textFormat: Text.PlainText
                                        font.family: isToday ? root.uiFont : root.regularUiFont
                                        font.pixelSize: 13
                                        font.weight: isToday ? Font.DemiBold : Font.Normal
                                        font.features: ({ "tnum": 1 })
                                        color: {
                                            if (isToday) return "#ffffff";
                                            if (!modelData.inMonth) return Qt.rgba(1, 1, 1, 0.28);
                                            return isSelected || dayHover.hovered
                                                ? "#ffffff"
                                                : Qt.rgba(1, 1, 1, 0.86);
                                        }
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                    }

                                    HoverHandler { id: dayHover }
                                    MouseArea {
                                        id: dayPress
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.selectedYear = modelData.year;
                                            root.selectedMonth = modelData.month;
                                            root.selectedDay = modelData.day;
                                            if (!modelData.inMonth) {
                                                root.goToMonth(modelData.year, modelData.month, "month");
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
