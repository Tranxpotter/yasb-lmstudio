pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Common
import Yasb.Themes

// LmStudio popup: header, GPU strip, Loaded / Available lists, footer; data in, actions out.
BackdropPopup {
    id: popup

    required property var settings
    // { identifier, modelKey, name, status, queued, contextLength, maxContext, parallel, sizeBytes, quant, ttlMs, lastUsedTime, live, pending, startedAt }
    property var loaded: []
    // not-loaded catalog models: { key, name, quant, sizeBytes, maxContext, type }
    property var available: []
    property bool online: true
    property string offlineText: ""
    property string psNote: ""
    property string catalogNote: ""
    property string actionError: ""
    property string apiBase: ""
    // { name, utilization, memUsed, memTotal, temp, powerDraw, fanSpeed } or null
    property var gpu: null
    property real nowMs: 0
    property real maxHeight: 600
    property real listMaxHeight: 440
    property real updatedAt: 0

    signal loadRequested(string key, string name)
    signal unloadRequested(string identifier, string name)
    signal refreshRequested()
    signal dismissError()

    property bool loadedExpanded: true
    property bool availableExpanded: false
    property real reveal: 0

    objectName: "lmstudioPopup"
    title: qsTr("LM Studio")
    backdropItem: panel
    width: settings.popupWidth
    height: Math.min(column.implicitHeight, maxHeight)
    enter: NumberAnimation {
        target: popup
        property: "reveal"
        to: 1
        duration: popup.settings.popupOpenDuration
        easing.type: Easing.OutCubic
    }
    exit: NumberAnimation {
        target: popup
        property: "reveal"
        to: 0
        duration: popup.settings.popupCloseDuration
        easing.type: Easing.InCubic
    }
    onVisibleChanged: {
        if (!visible)
            reveal = 0
    }

    function stateColor(row) {
        switch (row.pending) {
        case "loading":
        case "unloading":
            return settings.pendingColor
        }
        switch (row.status) {
        case "generating":
            return settings.busyColor
        case "processingPrompt":
            return settings.promptColor
        case "computingEmbedding":
            return settings.embedColor
        case "idle":
            return settings.idleColor
        default:
            return settings.popupSecondaryTextColor
        }
    }

    function stateText(row) {
        if (row.pending)
            return row.pending
        switch (row.status) {
        case "generating":
            return qsTr("generating")
        case "processingPrompt":
            return qsTr("processing prompt")
        case "computingEmbedding":
            return qsTr("embedding")
        case "idle":
            return qsTr("idle")
        default:
            return qsTr("loaded")
        }
    }

    function elapsed(startedAt) {
        return Math.max(0, Math.round((nowMs - startedAt) / 1000))
    }

    function formatBytes(bytes) {
        if (!bytes || bytes <= 0)
            return "0 GB"
        const units = ["B", "KB", "MB", "GB", "TB"]
        let value = bytes
        let unit = 0
        while (value >= 1000 && unit < units.length - 1) {
            value /= 1000
            unit++
        }
        return (value >= 100 ? value.toFixed(0) : value >= 10 ? value.toFixed(1) : value.toFixed(2)) + " " + units[unit]
    }

    function formatContext(tokens) {
        if (!tokens || tokens <= 0)
            return ""
        if (tokens >= 1000000)
            return (tokens / 1048576).toFixed(2).replace(/\.?0+$/, "") + "M"
        if (tokens >= 1000)
            return Math.round(tokens / 1000) + "k"
        return String(tokens)
    }

    function formatVram(bytes) {
        if (!bytes || bytes <= 0)
            return "0"
        const gb = bytes / 1073741824
        return gb >= 100 ? gb.toFixed(0) : gb.toFixed(1)
    }

    function ttlText(ttlMs, lastUsedTime) {
        if (!ttlMs || ttlMs <= 0 || !lastUsedTime)
            return ""
        const left = ttlMs - (nowMs - lastUsedTime)
        if (left <= 0)
            return qsTr("expired")
        const minutes = Math.round(left / 60000)
        if (minutes >= 60)
            return Math.floor(minutes / 60) + "h " + (minutes % 60) + "m"
        return Math.max(1, minutes) + "m"
    }

    function loadedDetail(row) {
        if (row.pending === "loading")
            return qsTr("Loading… %1s").arg(elapsed(row.startedAt))
        if (row.pending === "unloading")
            return qsTr("Unloading…")
        const parts = []
        if (row.contextLength > 0)
            parts.push(qsTr("ctx %1").arg(formatContext(row.contextLength)))
        const ttl = ttlText(row.ttlMs, row.lastUsedTime)
        if (ttl !== "")
            parts.push(qsTr("TTL %1").arg(ttl))
        parts.push(formatBytes(row.sizeBytes))
        if (row.quant)
            parts.push(row.quant)
        return parts.join(" · ")
    }

    function availableDetail(row) {
        const parts = []
        if (row.quant)
            parts.push(row.quant)
        parts.push(formatBytes(row.sizeBytes))
        if (row.maxContext > 0)
            parts.push(qsTr("max ctx %1").arg(formatContext(row.maxContext)))
        if (row.type === "embedding")
            parts.push(qsTr("embedding"))
        return parts.join(" · ")
    }

    function summary() {
        if (!online)
            return qsTr("Offline")
        return qsTr("%1 loaded · %2 available").arg(loaded.length).arg(available.length)
    }

    Rectangle {
        id: panel

        anchors.fill: parent
        radius: popup.settings.popupRadius
        color: popup.settings.popupColor
        border.width: 1
        border.color: popup.settings.popupBorderColor
        opacity: popup.reveal
        scale: 0.85 + popup.reveal * 0.15
        transformOrigin: Item.Top
        clip: true

        component PopupText: Text {
            color: popup.settings.popupTextColor
            font: popup.settings.popupFont
            textFormat: Text.PlainText
        }

        component IconButton: AbstractButton {
            id: iconButton

            implicitWidth: 28
            implicitHeight: 28
            hoverEnabled: true
            contentItem: PopupText {
                text: iconButton.text
                color: popup.settings.popupSecondaryTextColor
                font: popup.settings.popupIconFont
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                radius: 4
                color: iconButton.hovered || iconButton.visualFocus ? popup.settings.popupHoverColor : "transparent"
            }
        }

        component FooterButton: Button {
            id: footerButton

            hoverEnabled: true
            leftPadding: 8
            rightPadding: 8
            HoverHandler {
                enabled: footerButton.enabled
                cursorShape: Qt.PointingHandCursor
            }
            contentItem: PopupText {
                text: footerButton.text
                color: !footerButton.enabled ? popup.settings.popupTertiaryTextColor
                    : footerButton.hovered || footerButton.visualFocus ? popup.settings.popupTextColor
                    : popup.settings.popupSecondaryTextColor
                font: popup.settings.popupSmallFont
            }
            background: Rectangle {
                radius: 4
                color: footerButton.hovered || footerButton.visualFocus ? popup.settings.popupHoverColor : "transparent"
            }
        }

        component ActionButton: Button {
            id: actionButton

            implicitHeight: 28
            leftPadding: 10
            rightPadding: 10
            topPadding: 0
            bottomPadding: 0
            hoverEnabled: true
            HoverHandler {
                enabled: actionButton.enabled
                cursorShape: Qt.PointingHandCursor
            }
            contentItem: PopupText {
                text: actionButton.text
                font: popup.settings.popupSmallFont
                color: !actionButton.enabled ? popup.settings.popupTertiaryTextColor : popup.settings.popupTextColor
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        component Badge: Rectangle {
            id: badge

            property string label
            property color tint: popup.settings.popupSecondaryTextColor

            implicitWidth: badgeText.implicitWidth + 12
            implicitHeight: badgeText.implicitHeight + 4
            radius: 5
            color: Qt.alpha(badge.tint, 0.14)

            PopupText {
                id: badgeText

                anchors.centerIn: parent
                text: badge.label
                color: badge.tint
                font: popup.settings.popupBadgeFont
            }
        }

        component Stat: Column {
            id: stat

            property string caption
            property string value

            spacing: 1
            PopupText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: stat.value
                font: popup.settings.popupValueFont
            }
            PopupText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: stat.caption
                color: popup.settings.popupTertiaryTextColor
                font: popup.settings.popupSmallFont
            }
        }

        component Chevron: Text {
            id: chevron

            property bool expanded: false

            text: "\uE76C"
            color: popup.settings.popupSecondaryTextColor
            font.family: popup.settings.popupIconFont.family
            font.pixelSize: 12
            rotation: expanded ? 90 : 0
            Behavior on rotation {
                NumberAnimation {
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        component QueueBadge: Rectangle {
            id: queueBadge

            property int waiting: 1

            visible: waiting > 0
            implicitWidth: queueText.implicitWidth + 10
            implicitHeight: queueText.implicitHeight + 4
            radius: 5
            color: Qt.alpha(popup.settings.promptColor, 0.16)

            PopupText {
                id: queueText

                anchors.centerIn: parent
                text: qsTr("+%1 queued").arg(queueBadge.waiting)
                color: popup.settings.promptColor
                font: popup.settings.popupBadgeFont
            }
        }

        component SectionHeader: ItemDelegate {
            id: sectionHeader

            property string title
            property int count
            property bool expanded: false

            width: parent.width
            implicitHeight: 38
            hoverEnabled: true
            padding: 0
            leftPadding: 16
            rightPadding: 16
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("%1, %2 models").arg(title).arg(count)
            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
            background: Rectangle {
                color: sectionHeader.hovered || sectionHeader.visualFocus ? popup.settings.popupHoverColor : "transparent"
            }
            contentItem: RowLayout {
                spacing: 8
                Chevron {
                    expanded: sectionHeader.expanded
                }
                PopupText {
                    text: sectionHeader.title
                    font: popup.settings.popupStrongFont
                }
                Badge {
                    label: String(sectionHeader.count)
                    tint: popup.settings.popupSecondaryTextColor
                }
                Item {
                    Layout.fillWidth: true
                }
            }
            onClicked: sectionHeader.expanded = !sectionHeader.expanded
        }

        component Collapsible: Item {
            id: collapsible

            property bool expanded: false
            default property alias bodyItems: body.data

            width: parent.width
            implicitHeight: expanded ? body.implicitHeight : 0
            clip: true
            Column {
                id: body

                width: collapsible.width
            }
        }

        ColumnLayout {
            id: column

            // content-sized so the popup height binding cannot squeeze it
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0

            // Header
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 12
                Layout.bottomMargin: 10
                spacing: 8

                PopupText {
                    objectName: "title"
                    text: qsTr("LM Studio")
                    font: popup.settings.popupTitleFont
                }
                Item {
                    Layout.fillWidth: true
                }
                PopupText {
                    objectName: "summary"
                    text: popup.summary()
                    font: popup.settings.popupSmallFont
                    color: popup.online ? popup.settings.popupTertiaryTextColor : popup.settings.offlineColor
                }
            }

            // GPU strip
            Rectangle {
                objectName: "gpuStrip"
                visible: popup.gpu !== null && popup.settings.showGpu
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 8
                implicitHeight: gpuRow.implicitHeight + 20
                radius: 6
                color: popup.settings.popupCardColor
                border.width: 1
                border.color: popup.settings.popupCardBorderColor

                RowLayout {
                    id: gpuRow

                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    spacing: 4

                    Stat {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        caption: qsTr("GPU")
                        value: popup.gpu ? Math.round(popup.gpu.utilization) + "%" : "—"
                    }
                    Stat {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        caption: qsTr("VRAM")
                        value: popup.gpu ? popup.formatVram(popup.gpu.memUsed) + " / " + popup.formatVram(popup.gpu.memTotal) + " GB" : "—"
                    }
                    Stat {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        caption: qsTr("TEMP")
                        value: popup.gpu && popup.gpu.temp > 0 ? popup.gpu.temp + " °C" : "—"
                    }
                    Stat {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        caption: qsTr("POWER")
                        value: popup.gpu && popup.gpu.powerDraw > 0 ? Math.round(popup.gpu.powerDraw) + " W" : "—"
                    }
                }
            }

            // Offline banner
            Rectangle {
                objectName: "offlineBanner"
                visible: !popup.online
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 8
                implicitHeight: offlineColumn.implicitHeight + 16
                radius: 6
                color: Qt.alpha(popup.settings.offlineColor, 0.12)

                ColumnLayout {
                    id: offlineColumn

                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 2
                    PopupText {
                        Layout.fillWidth: true
                        text: qsTr("Can't reach LM Studio at %1").arg(popup.apiBase)
                        font: popup.settings.popupStrongFont
                        color: popup.settings.offlineColor
                        wrapMode: Text.Wrap
                    }
                    PopupText {
                        Layout.fillWidth: true
                        visible: popup.offlineText !== ""
                        text: popup.offlineText
                        font: popup.settings.popupSmallFont
                        color: popup.settings.popupSecondaryTextColor
                        wrapMode: Text.Wrap
                    }
                }
            }

            // Live-status note
            PopupText {
                objectName: "psNote"
                visible: popup.online && popup.psNote !== ""
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 8
                text: qsTr("Live status unavailable: %1").arg(popup.psNote)
                font: popup.settings.popupSmallFont
                color: popup.settings.promptColor
                wrapMode: Text.Wrap
            }

            PopupText {
                objectName: "catalogNote"
                visible: popup.online && popup.catalogNote !== ""
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 8
                text: qsTr("Model list unavailable: %1").arg(popup.catalogNote)
                font: popup.settings.popupSmallFont
                color: popup.settings.promptColor
                wrapMode: Text.Wrap
            }

            // Action error banner
            Rectangle {
                objectName: "errorBanner"
                visible: popup.actionError !== ""
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 8
                implicitHeight: errorRow.implicitHeight + 12
                radius: 6
                color: Qt.alpha(popup.settings.offlineColor, 0.12)

                RowLayout {
                    id: errorRow

                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 4
                    spacing: 4
                    PopupText {
                        objectName: "errorText"
                        Layout.fillWidth: true
                        text: popup.actionError
                        font: popup.settings.popupSmallFont
                        color: popup.settings.offlineColor
                        wrapMode: Text.Wrap
                    }
                    IconButton {
                        objectName: "dismissError"
                        text: "\uE711"
                        Accessible.name: qsTr("Dismiss")
                        onClicked: popup.dismissError()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                implicitHeight: 1
                color: popup.settings.popupDividerColor
            }

            // Scrollable sections
            Flickable {
                id: scroller

                objectName: "scroller"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(scrollBody.implicitHeight, popup.listMaxHeight)
                clip: true
                contentWidth: width
                contentHeight: scrollBody.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}

                Column {
                    id: scrollBody

                    width: scroller.width

                    SectionHeader {
                        objectName: "loadedHeader"
                        title: qsTr("Loaded")
                        count: popup.loaded.length
                        expanded: popup.loadedExpanded
                        onExpandedChanged: popup.loadedExpanded = expanded
                    }
                    Collapsible {
                        expanded: popup.loadedExpanded

                        Column {
                            id: loadedList

                            width: parent.width

                            Repeater {
                                model: popup.loaded

                                delegate: ItemDelegate {
                                    id: loadedRow

                                    required property var modelData
                                    required property int index
                                    readonly property bool pending: modelData.pending !== ""
                                    readonly property bool loading: modelData.pending === "loading"

                                    objectName: "loadedRow" + index
                                    width: loadedList.width
                                    padding: 0
                                    leftPadding: 16
                                    rightPadding: 12
                                    topPadding: 8
                                    bottomPadding: 8
                                    hoverEnabled: true
                                    Accessible.name: qsTr("%1, %2").arg(modelData.name).arg(popup.stateText(modelData))
                                    background: Rectangle {
                                        color: loadedRow.hovered || loadedRow.visualFocus ? popup.settings.popupHoverColor : "transparent"
                                    }
                                    contentItem: RowLayout {
                                        spacing: 10

                                        BusyIndicator {
                                            visible: loadedRow.pending
                                            running: visible
                                            implicitWidth: 16
                                            implicitHeight: 16
                                            padding: 0
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            RowLayout {
                                                spacing: 6

                                                PopupText {
                                                    objectName: "name"
                                                    Layout.fillWidth: true
                                                    text: loadedRow.modelData.name
                                                    font: popup.settings.popupStrongFont
                                                    elide: Text.ElideRight
                                                }
                                                QueueBadge {
                                                    visible: !loadedRow.pending && loadedRow.modelData.queued > 1
                                                    waiting: loadedRow.modelData.queued - 1
                                                }
                                            }
                                            PopupText {
                                                objectName: "detail"
                                                Layout.fillWidth: true
                                                text: popup.loadedDetail(loadedRow.modelData)
                                                color: loadedRow.pending ? popup.settings.pendingColor : popup.settings.popupSecondaryTextColor
                                                font: popup.settings.popupSmallFont
                                                elide: Text.ElideRight
                                            }
                                        }
                                        Badge {
                                            objectName: "state"
                                            visible: !loadedRow.pending
                                            label: loadedRow.pending ? "" : popup.stateText(loadedRow.modelData)
                                            tint: popup.stateColor(loadedRow.modelData)
                                        }
                                        ActionButton {
                                            objectName: "unload"
                                            visible: !loadedRow.pending
                                            text: qsTr("Unload")
                                            Accessible.name: qsTr("Unload %1").arg(loadedRow.modelData.name)
                                            onClicked: popup.unloadRequested(loadedRow.modelData.identifier, loadedRow.modelData.name)
                                        }
                                    }
                                }
                            }
                            Item {
                                visible: popup.loaded.length === 0
                                width: loadedList.width
                                height: loadedEmptyText.implicitHeight + 14

                                PopupText {
                                    id: loadedEmptyText

                                    objectName: "loadedEmpty"
                                    x: 16
                                    y: 2
                                    width: loadedList.width - 32
                                    text: qsTr("No models loaded")
                                    color: popup.settings.popupSecondaryTextColor
                                    font: popup.settings.popupSmallFont
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: popup.settings.popupDividerColor
                    }

                    SectionHeader {
                        objectName: "availableHeader"
                        title: qsTr("Available")
                        count: popup.available.length
                        expanded: popup.availableExpanded
                        onExpandedChanged: popup.availableExpanded = expanded
                    }
                    Collapsible {
                        expanded: popup.availableExpanded

                        Column {
                            id: availableList

                            width: parent.width

                            Repeater {
                                model: popup.available

                                delegate: ItemDelegate {
                                    id: availableRow

                                    required property var modelData
                                    required property int index

                                    objectName: "availableRow" + index
                                    width: availableList.width
                                    padding: 0
                                    leftPadding: 16
                                    rightPadding: 12
                                    topPadding: 8
                                    bottomPadding: 8
                                    hoverEnabled: true
                                    Accessible.name: qsTr("%1, load").arg(modelData.name)
                                    background: Rectangle {
                                        color: availableRow.hovered || availableRow.visualFocus ? popup.settings.popupHoverColor : "transparent"
                                    }
                                    contentItem: RowLayout {
                                        spacing: 10

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            PopupText {
                                                objectName: "name"
                                                Layout.fillWidth: true
                                                text: availableRow.modelData.name
                                                font: popup.settings.popupStrongFont
                                                elide: Text.ElideRight
                                            }
                                            PopupText {
                                                objectName: "detail"
                                                Layout.fillWidth: true
                                                text: popup.availableDetail(availableRow.modelData)
                                                color: popup.settings.popupSecondaryTextColor
                                                font: popup.settings.popupSmallFont
                                                elide: Text.ElideRight
                                            }
                                        }
                                        ActionButton {
                                            objectName: "load"
                                            text: qsTr("Load")
                                            enabled: popup.online
                                            Accessible.name: qsTr("Load %1").arg(availableRow.modelData.name)
                                            onClicked: popup.loadRequested(availableRow.modelData.key, availableRow.modelData.name)
                                        }
                                    }
                                }
                            }
                            Item {
                                visible: popup.available.length === 0
                                width: availableList.width
                                height: availableEmptyText.implicitHeight + 14

                                PopupText {
                                    id: availableEmptyText

                                    objectName: "availableEmpty"
                                    x: 16
                                    y: 2
                                    width: availableList.width - 32
                                    text: !popup.online ? qsTr("Model list unavailable while offline") : popup.catalogNote !== "" ? qsTr("Model list unavailable") : popup.loaded.length === 0 ? qsTr("No models found on the LM Studio server") : qsTr("All downloaded models are loaded")
                                    color: popup.settings.popupSecondaryTextColor
                                    font: popup.settings.popupSmallFont
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                    }

                    Item {
                        width: 1
                        height: 6
                    }
                }
            }

            // Footer
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 1
                Layout.rightMargin: 1
                Layout.bottomMargin: 1
                implicitHeight: 40
                bottomLeftRadius: popup.settings.popupRadius - 1
                bottomRightRadius: popup.settings.popupRadius - 1
                color: popup.settings.popupSecondaryBackgroundColor

                Rectangle {
                    width: parent.width
                    height: 1
                    color: popup.settings.popupDividerColor
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 16
                    spacing: 8

                    FooterButton {
                        objectName: "refresh"
                        text: qsTr("Refresh")
                        onClicked: popup.refreshRequested()
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    PopupText {
                        objectName: "updated"
                        text: popup.updatedAt > 0 ? qsTr("Updated %1").arg(Qt.formatTime(new Date(popup.updatedAt), "HH:mm:ss")) : ""
                        color: popup.settings.popupTertiaryTextColor
                        font: popup.settings.popupSmallFont
                    }
                }
            }
        }
    }
}
