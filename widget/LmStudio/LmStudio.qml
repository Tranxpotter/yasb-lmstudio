pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes

// LM Studio bar widget: loaded models, live state, GPU card, load/unload.
Item {
    id: root

    component Settings: QtObject {
        required property Theme theme

        // LMSTUDIO_API_BASE overrides the default
        property string apiBase: Environment.value("LMSTUDIO_API_BASE") || "http://localhost:1234"
        // Bearer token (LMSTUDIO_API_KEY or LM_API_KEY); "" = no auth
        property string apiKey: Environment.value("LMSTUDIO_API_KEY") || Environment.value("LM_API_KEY")
        // `lms` CLI: name, path or argv list; LMSTUDIO_LMS_COMMAND overrides; "off" = REST only
        property var lmsCommand: {
            const override = Environment.value("LMSTUDIO_LMS_COMMAND")
            if (override === "")
                return "lms"
            return override === "off" ? "" : override
        }
        // host for `lms ps --host`; "" = local
        property string lmsHost: Environment.value("LMSTUDIO_LMS_HOST")
        // curl for REST calls: name, path or argv list
        property var curlCommand: "curl.exe"
        // ms between `lms ps` polls, popup closed / open
        property int statusInterval: 2000
        property int statusIntervalOpen: 1000
        // ms between catalog refreshes
        property int catalogInterval: 15000
        // ms before a REST request or `lms ps` run is given up
        property int catalogTimeout: 4000
        property int requestTimeout: 8000
        property int statusTimeout: 5000
        // context length sent with Load; 0 = LM Studio default
        property int loadContextLength: 0

        // GPU card index and refresh ms
        property int gpuIndex: 0
        property int gpuInterval: 2000

        // Bar label placeholders: {loaded} {state} {stateText} {queued} {total} {gpu} {vram} {vramPct} {temp} {power}
        property string icon: "\uE950"
        property int iconSize: theme.bar.iconFont.pixelSize
        property font font
        font.family: theme.bar.font.family
        font.pixelSize: theme.bar.font.pixelSize
        property font iconFont
        iconFont.family: theme.bar.iconFont.family
        iconFont.weight: theme.bar.iconFont.weight
        iconFont.variableAxes: theme.bar.iconFont.variableAxes
        property string label: "{loaded} {state}"
        property string alternateLabel: "{loaded}/{total} · {stateText}"
        property bool showGpu: true
        property bool tooltip: true
        property string hotkey: ""
        property color textColor: theme.colors.text
        property color gpuColor: theme.colors.textSecondary
        property color busyColor: theme.colors.success
        property color promptColor: theme.colors.warning
        property color embedColor: theme.colors.accent
        property color pendingColor: theme.colors.accent
        property color offlineColor: theme.colors.critical

        // Popup
        property int popupWidth: 480
        property int maxListHeight: 440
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
    readonly property string edge: bar.edge
    readonly property Settings settings: Settings {
        theme: root.theme
    }

    // ---- REST state
    property var catalogModels: []
    property bool catalogOk: false
    property string catalogError: ""
    property real catalogAt: 0

    // ---- `lms ps --json` state
    property var psRows: []
    property bool psOk: false
    property bool psTried: false
    property string psError: ""
    property real psAt: 0
    property int psDuration: 0

    // ---- pending actions: key/identifier -> { startedAt, doneAt, name, quant, sizeBytes }
    property var pendingLoads: ({})
    property var pendingUnloads: ({})
    property string actionError: ""
    property real nowMs: Date.now()
    property bool showAlternate: false

    readonly property bool online: catalogOk || psOk
    readonly property bool hasPending: Object.keys(pendingLoads).length > 0 || Object.keys(pendingUnloads).length > 0
    readonly property string psNote: lmsEnabled && psTried && !psOk ? psError : ""

    function argv(command) {
        if (command === null || command === undefined)
            return null
        if (typeof command === "string") {
            const trimmed = command.trim()
            return trimmed === "" ? null : [trimmed]
        }
        return command.length > 0 ? command : null
    }

    readonly property bool lmsEnabled: root.argv(root.settings.lmsCommand) !== null

    function toArray(value) {
        const out = []
        if (value && value.length !== undefined) {
            for (let i = 0; i < value.length; i++)
                out.push(value[i])
        }
        return out
    }

    // ---- merging -------------------------------------------------------------

    function restLoadedRows() {
        const rows = []
        for (const model of root.catalogModels) {
            for (const instance of model.loaded_instances || []) {
                rows.push({
                    identifier: instance.id,
                    modelKey: model.key,
                    name: model.display_name || model.key,
                    status: "",
                    queued: 0,
                    contextLength: instance.config ? instance.config.context_length || 0 : 0,
                    maxContext: model.max_context_length || 0,
                    parallel: instance.config ? instance.config.parallel || 0 : 0,
                    sizeBytes: model.size_bytes || 0,
                    quant: (model.quantization || {}).name || "",
                    ttlMs: 0,
                    lastUsedTime: 0,
                    live: false,
                    pending: "",
                    startedAt: 0
                })
            }
        }
        return rows
    }

    function psLoadedRows() {
        const rows = []
        for (const row of root.psRows) {
            rows.push({
                identifier: row.identifier || row.modelKey,
                modelKey: row.modelKey || row.identifier,
                name: row.displayName || row.modelKey || row.identifier,
                status: row.status || "",
                queued: row.queued || 0,
                contextLength: row.contextLength || 0,
                maxContext: row.maxContextLength || 0,
                parallel: row.parallel || 0,
                sizeBytes: row.sizeBytes || 0,
                quant: (row.quantization || {}).name || "",
                ttlMs: row.ttlMs || 0,
                lastUsedTime: row.lastUsedTime || 0,
                live: true,
                pending: "",
                startedAt: 0
            })
        }
        return rows
    }

    // Union of both sources: either alone can miss instances (no CLI, remote server, stale ps).
    function mergedLoadedRows() {
        const rows = []
        const seen = new Set()
        for (const row of root.psLoadedRows()) {
            seen.add(row.identifier)
            seen.add(row.modelKey)
            rows.push(row)
        }
        for (const row of root.restLoadedRows()) {
            if (seen.has(row.identifier) || seen.has(row.modelKey))
                continue
            rows.push(row)
        }
        return rows
    }

    readonly property var loadedRows: mergedLoadedRows()
    readonly property var loadedKeySet: {
        const keys = new Set()
        for (const row of root.loadedRows)
            keys.add(row.modelKey)
        return keys
    }

    readonly property var loadedView: {
        const view = []
        const present = new Set()
        for (const row of root.loadedRows) {
            present.add(row.modelKey)
            const unloading = root.pendingUnloads[row.identifier]
            view.push(Object.assign({}, row, {
                pending: unloading ? "unloading" : "",
                startedAt: unloading ? unloading.startedAt : 0
            }))
        }
        for (const key in root.pendingLoads) {
            if (present.has(key))
                continue
            const pending = root.pendingLoads[key]
            view.push({
                identifier: key,
                modelKey: key,
                name: pending.name || key,
                status: "",
                queued: 0,
                contextLength: 0,
                maxContext: 0,
                parallel: 0,
                sizeBytes: pending.sizeBytes || 0,
                quant: pending.quant || "",
                ttlMs: 0,
                lastUsedTime: 0,
                live: false,
                pending: "loading",
                startedAt: pending.startedAt
            })
        }
        return view
    }

    readonly property var availableView: {
        const rows = []
        for (const model of root.catalogModels) {
            if (root.loadedKeySet.has(model.key) || root.pendingLoads[model.key])
                continue
            rows.push({
                key: model.key,
                name: model.display_name || model.key,
                quant: (model.quantization || {}).name || "",
                sizeBytes: model.size_bytes || 0,
                maxContext: model.max_context_length || 0,
                type: model.type || ""
            })
        }
        return rows
    }

    readonly property string aggregateState: {
        if (!root.online)
            return "offline"
        if (Object.keys(root.pendingLoads).length > 0)
            return "loading"
        if (Object.keys(root.pendingUnloads).length > 0)
            return "unloading"
        if (root.loadedRows.some(row => row.status === "generating"))
            return "generating"
        if (root.loadedRows.some(row => row.status === "processingPrompt"))
            return "processingPrompt"
        if (root.loadedRows.some(row => row.status === "computingEmbedding"))
            return "computingEmbedding"
        return root.loadedRows.length > 0 ? "idle" : "empty"
    }
    readonly property string stateShort: aggregateState === "generating" ? "gen" : aggregateState === "processingPrompt" ? "prompt"
        : aggregateState === "computingEmbedding" ? "embed" : aggregateState === "idle" || aggregateState === "empty" ? "" : aggregateState
    readonly property string stateText: aggregateState === "processingPrompt" ? "processing prompt" : aggregateState === "computingEmbedding" ? "embedding" : aggregateState
    readonly property color stateColor: aggregateState === "generating" ? settings.busyColor : aggregateState === "processingPrompt" ? settings.promptColor
        : aggregateState === "computingEmbedding" ? settings.embedColor : aggregateState === "loading" || aggregateState === "unloading" ? settings.pendingColor
        : aggregateState === "offline" ? settings.offlineColor : settings.textColor

    // ---- GPU -----------------------------------------------------------------

    GpuMonitor {
        id: gpuMonitor

        gpuIndex: root.settings.gpuIndex
        updateInterval: root.settings.gpuInterval
    }

    readonly property var gpuInfo: gpuMonitor.available ? ({
        name: gpuMonitor.data.name || "",
        utilization: gpuMonitor.data.utilization || 0,
        memUsed: gpuMonitor.data.mem_used || 0,
        memTotal: gpuMonitor.data.mem_total || 0,
        temp: gpuMonitor.data.temp || 0,
        powerDraw: gpuMonitor.data.power_draw || 0,
        fanSpeed: gpuMonitor.data.fan_speed || 0
    }) : null

    function vramText() {
        if (!root.gpuInfo || root.gpuInfo.memTotal <= 0)
            return "–"
        const used = root.gpuInfo.memUsed / 1073741824
        const total = root.gpuInfo.memTotal / 1073741824
        return (used >= 10 ? used.toFixed(1) : used.toFixed(2)) + "/" + Math.round(total) + " GB"
    }

    readonly property var placeholders: ({
        loaded: root.loadedRows.length,
        state: root.stateShort,
        stateText: root.stateText,
        queued: root.loadedRows.reduce((sum, row) => sum + Math.max(0, (row.queued || 1) - 1), 0),
        total: root.catalogModels.length,
        gpu: root.gpuInfo ? Math.round(root.gpuInfo.utilization) : "–",
        vram: root.vramText(),
        vramPct: root.gpuInfo && root.gpuInfo.memTotal > 0 ? Math.round(100 * root.gpuInfo.memUsed / root.gpuInfo.memTotal) + "%" : "–",
        temp: root.gpuInfo && root.gpuInfo.temp > 0 ? root.gpuInfo.temp : "–",
        power: root.gpuInfo && root.gpuInfo.powerDraw > 0 ? Math.round(root.gpuInfo.powerDraw) : "–"
    })

    function formatTemplate(template) {
        const values = root.placeholders
        return template.replace(/\{(\w+)\}/g, (match, key) => values[key] !== undefined ? String(values[key]) : match).trim()
    }

    // ---- REST through curl ----------------------------------------------------

    function restCommand(method, path, body, timeout) {
        const base = root.argv(root.settings.curlCommand)
        if (!base)
            return []
        const args = ["-s"]
        if (timeout > 0)
            args.push("-m", String(Math.max(1, Math.ceil(timeout / 1000))))
        args.push("-X", method)
        if (root.settings.apiKey !== "")
            args.push("-H", "Authorization: Bearer " + root.settings.apiKey)
        if (body !== null)
            args.push("-H", "Content-Type: application/json", "-d", JSON.stringify(body))
        args.push("-w", "\\n%{http_code}", root.settings.apiBase.replace(/\/+$/, "") + path)
        return base.concat(args)
    }

    // body then curl's -w status code
    function parseRestResponse(text) {
        const index = text.lastIndexOf("\n")
        const body = index >= 0 ? text.slice(0, index) : ""
        const status = index >= 0 ? parseInt(text.slice(index + 1).trim(), 10) : 0
        let json = null
        try {
            json = body.trim() !== "" ? JSON.parse(body) : {}
        } catch (problem) {
            json = null
        }
        return { status: isNaN(status) ? 0 : status, json: json }
    }

    function restErrorText(response) {
        if (!response)
            return qsTr("Connection failed")
        if (response.status === 401 || response.status === 403)
            return qsTr("Unauthorized — check the API key in YASB's .env")
        if (response.json && typeof response.json.error === "string" && response.json.error !== "")
            return response.json.error
        if (response.status === 0)
            return qsTr("Connection failed")
        return qsTr("HTTP %1").arg(response.status)
    }

    function processErrorText(error) {
        if (error.indexOf("Stopped after") >= 0)
            return qsTr("No response from LM Studio")
        if (error.indexOf("Exited with code 7") >= 0 || error.indexOf("Exited with code 28") >= 0)
            return qsTr("Connection failed")
        return error
    }

    function fetchCatalog() {
        if (catalogProc.running)
            return
        catalogProc.run()
    }

    function refreshNow() {
        root.fetchCatalog()
        if (root.lmsEnabled && !ps.running)
            ps.run()
    }

    // ---- actions ---------------------------------------------------------------

    function setPendingLoad(key, value) {
        const next = Object.assign({}, root.pendingLoads)
        if (value === null)
            delete next[key]
        else
            next[key] = value
        root.pendingLoads = next
    }

    function setPendingUnload(identifier, value) {
        const next = Object.assign({}, root.pendingUnloads)
        if (value === null)
            delete next[identifier]
        else
            next[identifier] = value
        root.pendingUnloads = next
    }

    function startAction(command, timeout, callback) {
        const action = restActionFactory.createObject(root, {
            command: command,
            timeout: timeout,
            callback: callback
        })
        if (action)
            action.run()
    }

    function requestLoad(key, name) {
        if (root.pendingLoads[key])
            return
        root.actionError = ""
        root.nowMs = Date.now()
        const model = root.catalogModels.find(item => item.key === key)
        root.setPendingLoad(key, {
            startedAt: root.nowMs,
            doneAt: 0,
            name: name,
            quant: model ? (model.quantization || {}).name || "" : "",
            sizeBytes: model ? model.size_bytes || 0 : 0
        })
        const body = { model: key }
        if (root.settings.loadContextLength > 0)
            body.context_length = root.settings.loadContextLength
        root.startAction(root.restCommand("POST", "/api/v1/models/load", body, 0), 0, function (response, error) {
            const current = root.pendingLoads[key]
            if (error !== "" || !response || response.status < 200 || response.status >= 300) {
                root.actionError = qsTr("Load failed: %1 — %2").arg(name).arg(error !== "" ? error : root.restErrorText(response))
                root.setPendingLoad(key, null)
                return
            }
            if (current)
                root.setPendingLoad(key, Object.assign({}, current, { doneAt: Date.now() }))
            root.refreshNow()
        })
    }

    function requestUnload(identifier, name) {
        if (root.pendingUnloads[identifier])
            return
        root.actionError = ""
        root.nowMs = Date.now()
        root.setPendingUnload(identifier, { startedAt: root.nowMs, doneAt: 0, name: name })
        root.startAction(root.restCommand("POST", "/api/v1/models/unload", { instance_id: identifier }, root.settings.requestTimeout), root.settings.requestTimeout, function (response, error) {
            if (error !== "" || !response || response.status < 200 || response.status >= 300) {
                root.actionError = qsTr("Unload failed: %1 — %2").arg(name).arg(error !== "" ? error : root.restErrorText(response))
                root.setPendingUnload(identifier, null)
                return
            }
            const current = root.pendingUnloads[identifier]
            if (current)
                root.setPendingUnload(identifier, Object.assign({}, current, { doneAt: Date.now() }))
            root.refreshNow()
        })
    }

    function settle() {
        const loads = root.pendingLoads
        for (const key in loads) {
            const pending = loads[key]
            if (pending.doneAt > 0 && (root.loadedKeySet.has(key) || root.nowMs - pending.doneAt > 5000)) {
                root.setPendingLoad(key, null)
                return
            }
        }
        const unloads = root.pendingUnloads
        for (const identifier in unloads) {
            const pending = unloads[identifier]
            if (pending.doneAt > 0 && (!root.loadedRows.some(row => row.identifier === identifier) || root.nowMs - pending.doneAt > 5000)) {
                root.setPendingUnload(identifier, null)
                return
            }
        }
    }

    // ---- polling ---------------------------------------------------------------

    Timer {
        interval: 500
        running: root.hasPending || popup.visible
        repeat: true
        onTriggered: {
            root.nowMs = Date.now()
            root.settle()
        }
    }

    Process {
        id: catalogProc

        command: root.restCommand("GET", "/api/v1/models", null, root.settings.catalogTimeout)
        format: "text"
        interval: root.settings.catalogInterval
        active: root.argv(root.settings.curlCommand) !== null
        timeout: root.settings.catalogTimeout
        onFinished: {
            const response = root.parseRestResponse(catalogProc.output)
            root.catalogAt = Date.now()
            if (response.status >= 200 && response.status < 300 && response.json && Array.isArray(response.json.models)) {
                root.catalogOk = true
                root.catalogError = ""
                root.catalogModels = root.toArray(response.json.models)
                root.settle()
                return
            }
            root.catalogOk = false
            root.catalogError = root.restErrorText(response)
        }
        onFailed: {
            root.catalogAt = Date.now()
            root.catalogOk = false
            root.catalogError = root.processErrorText(catalogProc.error)
            root.settle()
        }
    }

    Process {
        id: ps

        command: {
            const argv = root.argv(root.settings.lmsCommand)
            if (!argv)
                return []
            const args = ["ps"]
            if (root.settings.lmsHost !== "")
                args.push("--host", root.settings.lmsHost)
            return argv.concat(args.concat(["--json"]))
        }
        format: "json"
        interval: popup.visible ? root.settings.statusIntervalOpen : root.settings.statusInterval
        active: root.lmsEnabled
        timeout: root.settings.statusTimeout
        onFinished: {
            root.psTried = true
            root.psOk = true
            root.psError = ""
            root.psRows = root.toArray(ps.data)
            root.psAt = Date.now()
            root.psDuration = ps.duration
            root.settle()
            if (!root.catalogOk && !catalogProc.running)
                root.fetchCatalog()
        }
        onFailed: {
            root.psTried = true
            root.psOk = false
            root.psError = ps.error
            root.psAt = Date.now()
            root.psDuration = ps.duration
            root.settle()
            // catalog is the other half of online; check now
            if (!catalogProc.running && Date.now() - root.catalogAt > 1500)
                root.fetchCatalog()
        }
    }

    Component {
        id: restActionFactory

        Process {
            id: actionProcess

            property var callback: null

            format: "text"
            onFinished: {
                const callback = actionProcess.callback
                actionProcess.callback = null
                const response = root.parseRestResponse(actionProcess.output)
                Qt.callLater(function () { actionProcess.destroy() })
                if (callback)
                    callback(response, "")
            }
            onFailed: {
                const callback = actionProcess.callback
                actionProcess.callback = null
                const error = root.processErrorText(actionProcess.error)
                Qt.callLater(function () { actionProcess.destroy() })
                if (callback)
                    callback(null, error)
            }
        }
    }

    Hotkey {
        keys: root.settings.hotkey
        onActivated: root.togglePopup()
    }

    // ---- popup -----------------------------------------------------------------

    function placePopup() {
        popup.place(root, root.bar.edge, root.settings.popupGap, "center")
    }

    // apply place() geometry once the popup window exists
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

    function togglePopup() {
        if (popup.visible) {
            popup.close()
            return
        }
        root.nowMs = Date.now()
        root.fetchCatalog()
        if (root.lmsEnabled && !ps.running)
            ps.run()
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

    LmStudioPopup {
        id: popup

        anchor: root
        theme: root.theme
        settings: root.settings
        font: root.settings.popupFont
        maxHeight: Math.min(root.Screen.desktopAvailableHeight - 60, 900)
        listMaxHeight: Math.max(120, Math.min(root.settings.maxListHeight, maxHeight - 240))
        loaded: root.loadedView
        available: root.availableView
        online: root.online
        offlineText: root.catalogError || root.psError
        psNote: root.psNote
        catalogNote: root.online && root.catalogError !== "" ? root.catalogError : ""
        actionError: root.actionError
        apiBase: root.settings.apiBase
        gpu: root.gpuInfo
        nowMs: root.nowMs
        updatedAt: root.catalogAt
        onHeightChanged: {
            if (visible)
                root.placePopup()
        }
        onLoadRequested: function (key, name) { root.requestLoad(key, name) }
        onUnloadRequested: function (identifier, name) { root.requestUnload(identifier, name) }
        onRefreshRequested: {
            root.actionError = ""
            root.refreshNow()
        }
        onDismissError: root.actionError = ""
    }

    // ---- bar -------------------------------------------------------------------

    implicitWidth: barRow.implicitWidth
    implicitHeight: barRow.implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: qsTr("LM Studio, %1 loaded").arg(root.loadedRows.length)
    Accessible.onPressAction: root.togglePopup()
    Keys.onReturnPressed: root.togglePopup()
    Keys.onSpacePressed: root.togglePopup()

    Connections {
        target: root.Window.window

        function onVisibleChanged() {
            if (!root.Window.window?.visible)
                popup.hide()
        }
        function onXChanged() {
            if (popup.visible)
                root.placePopup()
        }
        function onYChanged() {
            if (popup.visible)
                root.placePopup()
        }
    }

    Row {
        id: barRow

        x: Math.max(0, Math.round((parent.width - width) / 2))
        height: parent.height
        spacing: 6

        Text {
            objectName: "icon"

            anchors.verticalCenter: parent.verticalCenter
            visible: root.settings.icon !== ""
            text: root.settings.icon
            textFormat: Text.PlainText
            color: root.stateColor
            font.family: root.settings.iconFont.family
            font.weight: root.settings.iconFont.weight
            font.variableAxes: root.settings.iconFont.variableAxes
            font.pixelSize: root.settings.iconSize
        }
        Label {
            objectName: "label"

            anchors.verticalCenter: parent.verticalCenter
            visible: text !== "" && (!root.bar.vertical || root.settings.icon === "")
            text: root.formatTemplate(root.showAlternate ? root.settings.alternateLabel : root.settings.label)
            textFormat: Text.PlainText
            color: root.stateColor
            font: root.settings.font
        }
        Label {
            objectName: "gpu"

            anchors.verticalCenter: parent.verticalCenter
            visible: root.settings.showGpu && root.gpuInfo !== null && !root.showAlternate && !root.bar.vertical
            text: "· " + Math.round(root.gpuInfo ? root.gpuInfo.utilization : 0) + "%"
            textFormat: Text.PlainText
            color: root.settings.gpuColor
            font: root.settings.font
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: event => {
            if (event.button === Qt.LeftButton)
                root.togglePopup()
            else
                root.showAlternate = !root.showAlternate
        }
    }

    ToolTip {
        objectName: "tooltip"

        popupType: Popup.Window
        visible: root.settings.tooltip && mouse.containsMouse && !popup.visible
        delay: 400
        text: qsTr("LM Studio · %1 loaded · %2").arg(root.loadedRows.length).arg(root.online ? root.stateText : "offline")
        x: root.edge === "left" ? root.width + 6 : root.edge === "right" ? -implicitWidth - 6 : (root.width - implicitWidth) / 2
        y: root.bar.vertical ? (root.height - implicitHeight) / 2 : root.edge === "bottom" ? -implicitHeight - 6 : root.height + 6
    }
}
