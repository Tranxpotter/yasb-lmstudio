pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes

// Test-only: LmStudioPopup.qml with injected data (GpuMonitor has no GPU under Wine).
Item {
    id: root

    component Settings: QtObject {
        required property Theme theme

        property int iconSize: theme.bar.iconFont.pixelSize
        property font font
        font.family: theme.bar.font.family
        font.pixelSize: theme.bar.font.pixelSize
        property color textColor: theme.colors.text
        property color gpuColor: theme.colors.textSecondary
        property color busyColor: theme.colors.success

        property int popupWidth: 480
        property color popupColor: theme.popup.background
        property color popupBorderColor: theme.popup.border
        property color popupTextColor: theme.colors.text
        property color popupSecondaryTextColor: theme.colors.textSecondary
        property color popupTertiaryTextColor: theme.colors.textTertiary
        property color popupHoverColor: theme.colors.hover
        property color popupDividerColor: theme.colors.divider
        property color popupSecondaryBackgroundColor: theme.colors.backgroundSecondary
        property color popupCardColor: theme.colors.card
        property color popupCardBorderColor: theme.colors.cardBorder
        property color idleColor: theme.colors.textSecondary
        property bool showGpu: true
        property color promptColor: theme.colors.warning
        property color embedColor: theme.colors.accent
        property color pendingColor: theme.colors.accent
        property color offlineColor: theme.colors.critical
        property real popupRadius: theme.popup.radius
        property real popupGap: theme.popup.gap
        property int popupOpenDuration: theme.popup.openDuration
        property int popupCloseDuration: theme.popup.closeDuration
        property font popupFont
        popupFont.family: theme.popup.font.family
        popupFont.pixelSize: 13
        property font popupSmallFont
        popupSmallFont.family: theme.popup.font.family
        popupSmallFont.pixelSize: 12
        property font popupBadgeFont
        popupBadgeFont.family: theme.popup.font.family
        popupBadgeFont.pixelSize: 11
        popupBadgeFont.weight: 600
        property font popupTitleFont
        popupTitleFont.family: theme.popup.font.family
        popupTitleFont.pixelSize: 16
        popupTitleFont.weight: 600
        property font popupStrongFont
        popupStrongFont.family: theme.popup.font.family
        popupStrongFont.pixelSize: 13
        popupStrongFont.weight: 600
        property font popupValueFont
        popupValueFont.family: theme.popup.font.family
        popupValueFont.pixelSize: 15
        popupValueFont.weight: 600
        property font popupIconFont
        popupIconFont.family: theme.popup.iconFont.family
        popupIconFont.pixelSize: 14
    }

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property Settings settings: Settings {
        theme: root.theme
    }

    property real nowMs: Date.now()
    property var fakeGpu: ({
        name: "NVIDIA GeForce RTX 4090",
        utilization: 87.4,
        memUsed: 19327352832,
        memTotal: 25769803776,
        temp: 63,
        powerDraw: 212.4,
        fanSpeed: 45
    })
    property var fakeLoaded: [
        {
            identifier: "solstice/solstice-8b", modelKey: "solstice/solstice-8b", name: "Solstice 8B",
            status: "generating", queued: 3, contextLength: 65536, maxContext: 131072, parallel: 4,
            sizeBytes: 5234567890, quant: "Q4_K_M", ttlMs: 3600000, lastUsedTime: Date.now() - 60000,
            live: true, pending: "", startedAt: 0
        },
        {
            identifier: "cobalt/cobalt-4b", modelKey: "cobalt/cobalt-4b", name: "Cobalt 4B",
            status: "processingPrompt", queued: 1, contextLength: 131072, maxContext: 131072, parallel: 2,
            sizeBytes: 2345678901, quant: "Q4_0", ttlMs: 3600000, lastUsedTime: Date.now() - 60000,
            live: true, pending: "", startedAt: 0
        },
        {
            identifier: "embedco/text-embed-base", modelKey: "embedco/text-embed-base",
            name: "Embed Base", status: "idle", queued: 0, contextLength: 512, maxContext: 512,
            parallel: 1, sizeBytes: 456789012, quant: "F16", ttlMs: 0, lastUsedTime: 0, live: true,
            pending: "", startedAt: 0
        }
    ]
    property var fakeAvailable: [
        { key: "lumen/lumen-14b-instruct", name: "Lumen 14B Instruct", quant: "Q4_K_M", sizeBytes: 9123456789, maxContext: 131072, type: "llm" },
        { key: "embedco/text-embed-mini", name: "Embed Mini", quant: "Q8_0", sizeBytes: 123456789, maxContext: 2048, type: "embedding" }
    ]

    Timer {
        interval: 500
        running: true
        repeat: true
        onTriggered: root.nowMs = Date.now()
    }

    implicitWidth: barRow.implicitWidth
    implicitHeight: barRow.implicitHeight

    Row {
        id: barRow

        height: parent.height
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "\uE950"
            color: root.settings.busyColor
            font.family: root.theme.bar.iconFont.family
            font.pixelSize: root.settings.iconSize
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: "3 gen"
            color: root.settings.busyColor
            font: root.settings.font
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: "· " + Math.round(root.fakeGpu.utilization) + "%"
            color: root.settings.gpuColor
            font: root.settings.font
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.toggle()
    }

    function placePopup() {
        popup.place(root, root.bar.edge, root.settings.popupGap, "center")
    }

    function syncPopupWindow() {
        const win = popup.window
        if (!win || !popup.visible)
            return
        const frame = win.frame
        if (win.x !== frame.x)
            win.setX(frame.x)
        if (win.y !== frame.y)
            win.setY(frame.y)
        if (win.width !== frame.width)
            win.setWidth(frame.width)
        if (win.height !== frame.height)
            win.setHeight(frame.height)
    }

    function toggle() {
        if (popup.visible) {
            popup.close()
            return
        }
        root.nowMs = Date.now()
        root.placePopup()
        popup.open()
        openFix.restart()
    }

    Timer {
        id: openFix

        interval: 40
        repeat: false
        onTriggered: root.syncPopupWindow()
    }

    Timer {
        id: openOnStart

        interval: 800
        repeat: false
        running: true
        onTriggered: root.toggle()
    }

    LmStudioPopup {
        id: popup

        anchor: root
        theme: root.theme
        settings: root.settings
        font: root.settings.popupFont
        maxHeight: 700
        listMaxHeight: 320
        loaded: root.fakeLoaded
        available: root.fakeAvailable
        online: true
        gpu: root.fakeGpu
        nowMs: root.nowMs
        updatedAt: Date.now()
        onHeightChanged: {
            if (visible)
                root.placePopup()
        }
    }
}
