import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../BakModel.js" as BakModel

Column {
  id: root

  property var service: null
  signal requestCredsEnable()
  signal requestScheduleInstall(string interval)
  signal requestScheduleRemove()

  width: parent ? parent.width : Style.space(400)
  spacing: Style.spacing.md

  // Exact bak 2.0.0 symlink_policy values (crates/bak-cli/src/ops.rs:4100-4131)
  readonly property var symlinkPolicies: [
    { value: "platform-default", label: "Platform default", hint: "Follows bak's OS default policy." },
    { value: "preserve-relative", label: "Preserve relative", hint: "Always recreate validated relative symlinks." },
    { value: "copy-content", label: "Copy content", hint: "Materialize symlink targets as regular file copies." },
    { value: "skip", label: "Skip", hint: "Skip symlink entries and keep existing files untouched." }
  ]

  readonly property color subtleText: Util.alpha(Commons.Color.popups.text, 0.78)

  // Exact bak 2.0.0 schedule interval options (BakModel.VALID_SCHEDULE_INTERVALS)
  readonly property var scheduleIntervals: [
    { label: "5m", seconds: 300 },
    { label: "15m", seconds: 900 },
    { label: "30m", seconds: 1800 },
    { label: "1h", seconds: 3600 }
  ]

  // Exact bak 2.0.0 MAX_DEBOUNCE_SECONDS (crates/bak-core/src/config.rs:7)
  readonly property int minDebounceSeconds: 1
  readonly property int maxDebounceSeconds: 86400

  readonly property var configData: (root.service && root.service.configData) ? root.service.configData : null
  readonly property bool configLoaded: Boolean(root.configData && root.configData.loaded)
  readonly property var scheduleData: (root.service && root.service.scheduleData) ? root.service.scheduleData : null
  readonly property var hookData: (root.service && root.service.hookData) ? root.service.hookData : null
  readonly property var hookSnippets: (root.hookData && Array.isArray(root.hookData.snippets)) ? root.hookData.snippets : []

  readonly property bool bakMissing: Boolean(root.service && root.service.bakMissing)
  readonly property bool isBusy: Boolean(root.service && root.service.busy)
  readonly property bool controlsDisabled: !root.service || root.isBusy || root.bakMissing
  readonly property bool showSkeleton: Boolean(root.service && !root.configLoaded && root.isBusy)

  readonly property bool credsEnabled: root.configLoaded
    ? Boolean(root.configData.includeCredentials)
    : Boolean(root.service && root.service.includeCredentials)
  readonly property string credsEnabledAt: (root.configLoaded && root.configData.includeCredentialsEnabledAt)
    ? String(root.configData.includeCredentialsEnabledAt)
    : (root.service && root.service.includeCredentialsEnabledAt ? String(root.service.includeCredentialsEnabledAt) : "")
  readonly property string storeModeText: (root.service && root.service.storeMode)
    ? String(root.service.storeMode)
    : "Not initialized"

  readonly property int savedDebounce: (root.configLoaded && root.configData.debounceSeconds > 0)
    ? Number(root.configData.debounceSeconds)
    : 60
  readonly property int savedVolatileDebounce: (root.configLoaded && root.configData.volatileDebounceSeconds > 0)
    ? Number(root.configData.volatileDebounceSeconds)
    : 900
  readonly property string savedSymlinkPolicy: (root.configLoaded && root.configData.symlinkPolicy)
    ? String(root.configData.symlinkPolicy)
    : "platform-default"

  readonly property bool scheduleInstalled: (root.scheduleData && root.scheduleData.loaded)
    ? Boolean(root.scheduleData.installed)
    : Boolean(root.service && root.service.schedulerInstalled)
  readonly property bool scheduleEnabled: (root.scheduleData && root.scheduleData.loaded)
    ? Boolean(root.scheduleData.enabled)
    : Boolean(root.service && root.service.schedulerEnabled)
  readonly property string scheduleBackend: (root.scheduleData && root.scheduleData.backend)
    ? String(root.scheduleData.backend)
    : (root.service && root.service.schedulerBackend ? String(root.service.schedulerBackend) : "systemd-user")
  readonly property int currentIntervalSeconds: (root.scheduleData && root.scheduleData.loaded && root.scheduleData.intervalSeconds > 0)
    ? Number(root.scheduleData.intervalSeconds)
    : (root.service && root.service.schedulerIntervalSeconds > 0 ? Number(root.service.schedulerIntervalSeconds) : 0)
  readonly property string lastRunAt: (root.service && root.service.schedulerLastRunAt)
    ? String(root.service.schedulerLastRunAt)
    : ""

  property int debounceDraft: 60
  property int volatileDraft: 900
  property bool debounceDirty: false
  property bool volatileDirty: false
  property string selectedInterval: "30m"
  property bool intervalTouched: false
  property int pendingSaveSeq: 0
  property string pendingSaveKey: ""
  property string savedNoticeKey: ""
  property string savedNoticeValue: ""
  property var expandedHooks: ({})

  function parseDebounceText(rawText, fallback) {
    const trimmed = String(rawText === undefined || rawText === null ? "" : rawText).trim()
    if (trimmed === "") return { valid: true, value: Math.round(Number(fallback)) }
    if (!/^\d+$/.test(trimmed)) return { valid: false, value: NaN }
    const n = Number(trimmed)
    if (!isFinite(n) || n < root.minDebounceSeconds || n > root.maxDebounceSeconds) {
      return { valid: false, value: n }
    }
    return { valid: true, value: n }
  }

  readonly property var debounceParsed: root.parseDebounceText(
    debounceField.field && debounceField.field.contentItem ? debounceField.field.contentItem.text : "",
    root.debounceDraft
  )
  readonly property bool debounceValid: root.debounceParsed.valid
  readonly property bool debounceHasChange: root.debounceValid && root.debounceParsed.value !== root.savedDebounce

  readonly property var volatileParsed: root.parseDebounceText(
    volatileField.field && volatileField.field.contentItem ? volatileField.field.contentItem.text : "",
    root.volatileDraft
  )
  readonly property bool volatileValid: root.volatileParsed.valid
  readonly property bool volatileHasChange: root.volatileValid && root.volatileParsed.value !== root.savedVolatileDebounce

  readonly property string activePolicyHint: {
    for (let i = 0; i < root.symlinkPolicies.length; i++) {
      if (root.symlinkPolicies[i].value === root.savedSymlinkPolicy) {
        return root.symlinkPolicies[i].hint
      }
    }
    return ""
  }

  function formatInterval(seconds) {
    const s = Number(seconds || 0)
    if (s <= 0) return "None"
    if (s % 3600 === 0) return (s / 3600) + "h"
    if (s % 60 === 0) return (s / 60) + "m"
    return s + "s"
  }

  function intervalLabelForSeconds(seconds) {
    const s = Number(seconds || 0)
    for (let i = 0; i < root.scheduleIntervals.length; i++) {
      if (root.scheduleIntervals[i].seconds === s) return root.scheduleIntervals[i].label
    }
    return ""
  }

  function clampDebounce(raw, fallback) {
    const n = Math.round(Number(raw))
    if (!isFinite(n)) return fallback
    return Math.max(root.minDebounceSeconds, Math.min(root.maxDebounceSeconds, n))
  }

  function syncDrafts() {
    if (!root.debounceDirty) root.debounceDraft = root.savedDebounce
    if (!root.volatileDirty) root.volatileDraft = root.savedVolatileDebounce
    if (!root.intervalTouched) {
      const matched = root.intervalLabelForSeconds(root.currentIntervalSeconds)
      if (matched !== "") root.selectedInterval = matched
    }
  }

  function applyDebounce(key, fieldItem, currentDraft) {
    if (!root.service || root.controlsDisabled) return
    const input = fieldItem && fieldItem.field ? fieldItem.field.contentItem : null
    const parsed = root.parseDebounceText(input ? input.text : "", currentDraft)
    if (!parsed.valid) return
    const val = parsed.value
    if (val === (key === "debounce_seconds" ? root.savedDebounce : root.savedVolatileDebounce)) return
    if (key === "debounce_seconds") {
      root.debounceDraft = val
      root.debounceDirty = true
    } else if (key === "volatile_debounce_seconds") {
      root.volatileDraft = val
      root.volatileDirty = true
    }
    root.savedNoticeKey = ""
    root.savedNoticeValue = ""
    const started = root.service.setConfigValue(key, val) === true
    if (started) {
      root.pendingSaveSeq = Number(root.service.configSaveSeq || 0)
      root.pendingSaveKey = key
    } else {
      root.pendingSaveSeq = 0
      root.pendingSaveKey = ""
    }
  }

  function applySymlinkPolicy(policy) {
    if (!root.service || root.controlsDisabled || policy === root.savedSymlinkPolicy) return
    root.savedNoticeKey = ""
    root.savedNoticeValue = ""
    const started = root.service.setConfigValue("symlink_policy", policy) === true
    if (started) {
      root.pendingSaveSeq = Number(root.service.configSaveSeq || 0)
      root.pendingSaveKey = "symlink_policy"
    } else {
      root.pendingSaveSeq = 0
      root.pendingSaveKey = ""
    }
  }

  function toggleHookExpanded(idx) {
    const next = Object.assign({}, root.expandedHooks)
    const k = String(idx)
    next[k] = !Boolean(next[k])
    root.expandedHooks = next
  }

  function isHookExpanded(idx) {
    return Boolean(root.expandedHooks[String(idx)])
  }

  Component.onCompleted: root.syncDrafts()
  onSavedDebounceChanged: root.syncDrafts()
  onSavedVolatileDebounceChanged: root.syncDrafts()
  onCurrentIntervalSecondsChanged: root.syncDrafts()

  Connections {
    target: root.service
    enabled: root.service !== null

    function onConfigDataChanged() {
      root.syncDrafts()
    }

    function onLastConfigSaveChanged() {
      if (!root.service) return
      const res = BakModel.resolveConfigSaveNotice(
        root.pendingSaveSeq,
        root.pendingSaveKey,
        root.service.lastConfigSave
      )
      if (!res.matched) return
      root.pendingSaveSeq = res.pendingSaveSeq
      root.pendingSaveKey = res.pendingSaveKey
      root.savedNoticeKey = res.savedNoticeKey
      root.savedNoticeValue = res.savedNoticeValue
      if (res.succeeded) {
        if (res.savedNoticeKey === "debounce_seconds") root.debounceDirty = false
        else if (res.savedNoticeKey === "volatile_debounce_seconds") root.volatileDirty = false
        root.syncDrafts()
        savedClearTimer.restart()
      }
    }
  }

  Timer {
    id: savedClearTimer
    interval: 3500
    onTriggered: {
      root.savedNoticeKey = ""
      root.savedNoticeValue = ""
    }
  }

  // bakMissing note.
  Rectangle {
    visible: root.bakMissing
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.urgent, 0.10)
    implicitHeight: configMissingText.implicitHeight + Style.spacing.md * 2

    Text {
      id: configMissingText
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.lg
      anchors.rightMargin: Style.spacing.lg
      wrapMode: Text.Wrap
      color: Commons.Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      text: "Configuration unavailable: install bak-cli and make sure `bak` is on PATH."
    }
  }

  // Loading skeleton.
  Column {
    visible: root.showSkeleton
    width: parent.width
    spacing: Style.spacing.sm

    Repeater {
      model: 3
      Rectangle {
        width: parent.width
        height: Style.space(50)
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.foreground, 0.06)

        Column {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.spacing.md
          anchors.rightMargin: Style.spacing.md
          spacing: Style.spacing.xs

          Rectangle {
            width: parent.width * 0.36
            height: Style.space(10)
            radius: Style.space(3)
            color: Util.alpha(Commons.Color.foreground, 0.10)
          }

          Rectangle {
            width: parent.width * 0.78
            height: Style.space(8)
            radius: Style.space(3)
            color: Util.alpha(Commons.Color.foreground, 0.07)
          }
        }
      }
    }
  }

  // Section 1 — Security & Credentials.
  Column {
    visible: !root.showSkeleton
    width: parent.width
    spacing: Style.spacing.sm

    PanelSectionHeader {
      text: "Security & credentials"
      width: parent.width
    }

    RowLayout {
      width: parent.width
      spacing: Style.spacing.md

      Column {
        Layout.fillWidth: true
        spacing: Style.spacing.xxs

        Row {
          spacing: Style.spacing.sm

          Text {
            textFormat: Text.PlainText
            text: "Include credentials"
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }

          Rectangle {
            radius: Style.cornerRadius
            color: Util.alpha(root.credsEnabled ? Commons.Color.warning : Commons.Color.accent, 0.16)
            implicitWidth: credsStatePill.implicitWidth + Style.spacing.md * 2
            implicitHeight: credsStatePill.implicitHeight + Style.spacing.hairline * 2
            anchors.verticalCenter: parent.verticalCenter

            Text {
              id: credsStatePill
              textFormat: Text.PlainText
              anchors.centerIn: parent
              color: root.credsEnabled ? Commons.Color.warning : Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
              text: root.credsEnabled ? "ON" : "OFF"
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          wrapMode: Text.Wrap
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          text: root.credsEnabled
            ? (root.credsEnabledAt !== ""
               ? "Enabled at " + BakModel.shortTimestamp(root.credsEnabledAt)
               : "Tier-1 credential files are included in backups.")
            : "OFF (recommended). Enabling requires explicit confirmation."
        }
      }

      ToggleSwitch {
        checked: root.credsEnabled
        interactive: !root.controlsDisabled
        busy: root.controlsDisabled
        accent: root.credsEnabled ? Commons.Color.warning : Commons.Color.accent
        opacity: root.controlsDisabled ? 0.5 : 1.0
        onToggled: {
          if (root.controlsDisabled) return
          if (!root.credsEnabled) {
            root.requestCredsEnable()
          } else {
            root.service.setIncludeCredentials(false, false)
          }
        }
      }
    }

    Column {
      width: parent.width
      spacing: Style.spacing.xxs

      Row {
        spacing: Style.spacing.sm

        Text {
          textFormat: Text.PlainText
          text: "Store mode"
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.foreground, 0.08)
          implicitWidth: storeModeLabel.implicitWidth + Style.spacing.sm * 2
          implicitHeight: storeModeLabel.implicitHeight + Style.spacing.hairline * 2
          anchors.verticalCenter: parent.verticalCenter

          Text {
            id: storeModeLabel
            textFormat: Text.PlainText
            anchors.centerIn: parent
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            text: root.storeModeText
          }
        }
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.Wrap
        color: root.subtleText
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        text: "Can only be changed here with confirmation."
      }
    }
  }

  PanelSeparator { visible: !root.showSkeleton }

  // Section 2 — Watcher & Symlinks.
  Column {
    visible: !root.showSkeleton
    width: parent.width
    spacing: Style.spacing.md

    PanelSectionHeader {
      text: "Watcher & symlinks"
      width: parent.width
    }

    // debounce_seconds
    RowLayout {
      width: parent.width
      spacing: Style.spacing.sm

      Column {
        Layout.fillWidth: true
        spacing: Style.spacing.xxs

        Text {
          textFormat: Text.PlainText
          text: "Debounce"
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          wrapMode: Text.Wrap
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          color: !root.debounceValid
            ? Commons.Color.urgent
            : (root.savedNoticeKey === "debounce_seconds"
               ? Commons.Color.accent
               : (root.debounceHasChange ? Commons.Color.warning : root.subtleText))
          text: !root.debounceValid
            ? "Enter 1–86400"
            : (root.savedNoticeKey === "debounce_seconds"
               ? ("Saved (" + (root.savedNoticeValue !== "" ? root.savedNoticeValue : String(root.savedDebounce)) + "s)")
               : (root.debounceHasChange
                  ? ("Unsaved · current " + root.savedDebounce + "s")
                  : ("debounce_seconds · 1–86400s · saved " + root.savedDebounce + "s")))
        }
      }

      NumberField {
        id: debounceField
        label: ""
        from: root.minDebounceSeconds
        to: root.maxDebounceSeconds
        stepSize: 1
        value: root.debounceDraft
        fieldWidth: Style.space(104)
        enabled: !root.controlsDisabled
        opacity: enabled ? 1.0 : 0.5
        onModified: function(v) {
          root.debounceDraft = root.clampDebounce(v, root.savedDebounce)
          root.debounceDirty = (root.debounceDraft !== root.savedDebounce)
          if (root.savedNoticeKey === "debounce_seconds") {
            root.savedNoticeKey = ""
            root.savedNoticeValue = ""
          }
        }
      }

      Button {
        text: "Apply"
        bordered: true
        enabled: !root.controlsDisabled && root.debounceHasChange
        opacity: enabled ? 1.0 : 0.5
        onClicked: root.applyDebounce("debounce_seconds", debounceField, root.debounceDraft)
      }
    }

    // volatile_debounce_seconds
    RowLayout {
      width: parent.width
      spacing: Style.spacing.sm

      Column {
        Layout.fillWidth: true
        spacing: Style.spacing.xxs

        Text {
          textFormat: Text.PlainText
          text: "Volatile debounce"
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          wrapMode: Text.Wrap
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          color: !root.volatileValid
            ? Commons.Color.urgent
            : (root.savedNoticeKey === "volatile_debounce_seconds"
               ? Commons.Color.accent
               : (root.volatileHasChange ? Commons.Color.warning : root.subtleText))
          text: !root.volatileValid
            ? "Enter 1–86400"
            : (root.savedNoticeKey === "volatile_debounce_seconds"
               ? ("Saved (" + (root.savedNoticeValue !== "" ? root.savedNoticeValue : String(root.savedVolatileDebounce)) + "s)")
               : (root.volatileHasChange
                  ? ("Unsaved · current " + root.savedVolatileDebounce + "s")
                  : ("volatile_debounce_seconds · 1–86400s · saved " + root.savedVolatileDebounce + "s")))
        }
      }

      NumberField {
        id: volatileField
        label: ""
        from: root.minDebounceSeconds
        to: root.maxDebounceSeconds
        stepSize: 1
        value: root.volatileDraft
        fieldWidth: Style.space(104)
        enabled: !root.controlsDisabled
        opacity: enabled ? 1.0 : 0.5
        onModified: function(v) {
          root.volatileDraft = root.clampDebounce(v, root.savedVolatileDebounce)
          root.volatileDirty = (root.volatileDraft !== root.savedVolatileDebounce)
          if (root.savedNoticeKey === "volatile_debounce_seconds") {
            root.savedNoticeKey = ""
            root.savedNoticeValue = ""
          }
        }
      }

      Button {
        text: "Apply"
        bordered: true
        enabled: !root.controlsDisabled && root.volatileHasChange
        opacity: enabled ? 1.0 : 0.5
        onClicked: root.applyDebounce("volatile_debounce_seconds", volatileField, root.volatileDraft)
      }
    }

    // symlink_policy
    Column {
      width: parent.width
      spacing: Style.spacing.xs

      RowLayout {
        width: parent.width
        spacing: Style.spacing.sm

        Column {
          Layout.fillWidth: true
          spacing: Style.spacing.xxs

          Text {
            textFormat: Text.PlainText
            text: "Symlink policy"
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }

          Text {
            textFormat: Text.PlainText
            text: "symlink_policy"
            color: root.subtleText
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        Text {
          visible: root.savedNoticeKey === "symlink_policy"
          textFormat: Text.PlainText
          text: root.savedNoticeValue !== "" ? ("Saved (" + root.savedNoticeValue + ")") : "Saved"
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Flow {
        width: parent.width
        spacing: Style.spacing.xs

        Repeater {
          model: root.symlinkPolicies

          Button {
            required property var modelData
            text: modelData.label
            bordered: true
            selected: root.savedSymlinkPolicy === modelData.value
            fontSize: Style.font.caption
            horizontalPadding: Style.spacing.md
            verticalPadding: Style.spacing.xs
            enabled: !root.controlsDisabled
            opacity: enabled ? 1.0 : 0.5
            onClicked: root.applySymlinkPolicy(modelData.value)
          }
        }
      }

      Text {
        visible: root.activePolicyHint !== ""
        textFormat: Text.PlainText
        width: parent.width
        wrapMode: Text.Wrap
        color: root.subtleText
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        text: root.activePolicyHint
      }
    }
  }

  PanelSeparator { visible: !root.showSkeleton }

  // Section 3 — Scheduled Backups.
  Column {
    visible: !root.showSkeleton
    width: parent.width
    spacing: Style.spacing.sm

    PanelSectionHeader {
      text: "Scheduled backups"
      width: parent.width
    }

    Rectangle {
      width: parent.width
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.foreground, 0.05)
      implicitHeight: schedGrid.implicitHeight + Style.spacing.md * 2

      GridLayout {
        id: schedGrid
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Style.spacing.md
        anchors.rightMargin: Style.spacing.md
        columns: 2
        columnSpacing: Style.spacing.lg
        rowSpacing: Style.spacing.xs

        Text {
          textFormat: Text.PlainText
          text: "Status"
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          wrapMode: Text.Wrap
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
          color: root.scheduleInstalled
            ? (root.scheduleEnabled ? Commons.Color.accent : Commons.Color.warning)
            : root.subtleText
          text: root.scheduleInstalled
            ? (root.scheduleEnabled ? "Installed · Enabled" : "Installed · Disabled")
            : "Not installed"
        }

        Text {
          textFormat: Text.PlainText
          text: "Backend"
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          elide: Text.ElideRight
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          text: root.scheduleBackend
        }

        Text {
          textFormat: Text.PlainText
          text: "Interval"
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          text: root.formatInterval(root.currentIntervalSeconds)
        }

        Text {
          textFormat: Text.PlainText
          text: "Last snapshot run"
          color: root.subtleText
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          elide: Text.ElideRight
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          text: root.lastRunAt !== "" ? BakModel.shortTimestamp(root.lastRunAt) : "Never recorded"
        }
      }
    }

    Flow {
      width: parent.width
      spacing: Style.spacing.xs

      Text {
        textFormat: Text.PlainText
        text: "Interval:"
        color: root.subtleText
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        height: Style.space(24)
        verticalAlignment: Text.AlignVCenter
      }

      Repeater {
        model: root.scheduleIntervals

        Button {
          required property var modelData
          text: modelData.label
          bordered: true
          selected: root.selectedInterval === modelData.label
          fontSize: Style.font.caption
          horizontalPadding: Style.spacing.md
          verticalPadding: Style.spacing.xs
          enabled: !root.controlsDisabled
          opacity: enabled ? 1.0 : 0.5
          onClicked: {
            root.selectedInterval = modelData.label
            root.intervalTouched = true
          }
        }
      }
    }

    Flow {
      width: parent.width
      spacing: Style.spacing.sm

      Button {
        text: root.scheduleInstalled ? "Update interval" : "Install timer"
        bordered: true
        accent: Commons.Color.accent
        enabled: !root.controlsDisabled
        opacity: enabled ? 1.0 : 0.5
        onClicked: root.requestScheduleInstall(root.selectedInterval)
      }

      Button {
        visible: root.scheduleInstalled
        text: "Remove timer"
        bordered: true
        accent: Commons.Color.urgent
        enabled: !root.controlsDisabled
        opacity: enabled ? 1.0 : 0.5
        onClicked: root.requestScheduleRemove()
      }
    }

    Text {
      visible: Boolean(root.service && root.service.schedulerQuietNote)
      textFormat: Text.PlainText
      width: parent.width
      wrapMode: Text.Wrap
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      text: "Quiet system note: last_run_at updates only when a scheduled run creates a snapshot; clean systems with zero changes can appear stale."
    }
  }

  PanelSeparator { visible: !root.showSkeleton }

  // Section 4 — Editor Hooks (read-only).
  Column {
    visible: !root.showSkeleton
    width: parent.width
    spacing: Style.spacing.sm

    PanelSectionHeader {
      text: "Editor hooks (read-only)"
      width: parent.width
    }

    Text {
      visible: root.hookSnippets.length === 0
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      text: "No hook snippets loaded. Run `bak hook install --agent <agent>` in a terminal to install agent hooks."
    }

    Column {
      visible: root.hookSnippets.length > 0
      width: parent.width
      spacing: Style.spacing.sm

      Repeater {
        model: root.hookSnippets

        Rectangle {
          id: hookCard
          required property var modelData
          required property int index

          readonly property string agentName: String(modelData && modelData.agent ? modelData.agent : "agent")
          readonly property string targetPath: String(modelData && modelData.targetPath ? modelData.targetPath : "")
          readonly property string snippetText: String(modelData && modelData.snippet ? modelData.snippet : "")
          readonly property bool expanded: root.isHookExpanded(index)

          width: parent.width
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.foreground, 0.05)
          implicitHeight: hookCol.implicitHeight + Style.spacing.sm * 2

          Column {
            id: hookCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.spacing.sm
            spacing: Style.spacing.xs

            RowLayout {
              width: parent.width
              spacing: Style.spacing.sm

              Rectangle {
                radius: Style.cornerRadius
                color: Util.alpha(Commons.Color.accent, 0.14)
                implicitWidth: hookAgentLabel.implicitWidth + Style.spacing.sm * 2
                implicitHeight: hookAgentLabel.implicitHeight + Style.spacing.hairline * 2

                Text {
                  id: hookAgentLabel
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  color: Commons.Color.accent
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  font.bold: true
                  text: hookCard.agentName
                }
              }

              Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                color: root.subtleText
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                text: hookCard.targetPath
              }

              Button {
                text: hookCard.expanded ? "Hide" : "Snippet"
                fontSize: Style.font.caption
                horizontalPadding: Style.spacing.sm
                verticalPadding: Style.spacing.xs
                onClicked: root.toggleHookExpanded(hookCard.index)
              }
            }

            Column {
              visible: hookCard.expanded
              width: parent.width
              spacing: Style.spacing.xs

              Rectangle {
                width: parent.width
                radius: Style.cornerRadius
                color: Util.alpha(Commons.Color.background, 0.45)
                implicitHeight: Math.min(Style.space(180), snippetEdit.contentHeight + Style.spacing.sm * 2)
                clip: true

                Flickable {
                  anchors.fill: parent
                  anchors.margins: Style.spacing.sm
                  contentWidth: width
                  contentHeight: snippetEdit.contentHeight
                  boundsBehavior: Flickable.StopAtBounds
                  clip: true

                  TextEdit {
                    id: snippetEdit
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    color: Commons.Color.foreground
                    selectionColor: Style.selectionFillFor(Commons.Color.foreground, Commons.Color.accent)
                    selectedTextColor: Commons.Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    text: hookCard.snippetText
                  }
                }
              }

              Text {
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                color: root.subtleText
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                text: "Run: bak hook install --agent " + hookCard.agentName
              }
            }
          }
        }
      }
    }
  }

  PanelSeparator { visible: !root.showSkeleton }

  // Section 5 — Encrypted Export / Import (CLI only).
  Rectangle {
    visible: !root.showSkeleton
    width: parent.width
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.muted, 0.12)
    implicitHeight: exportNote.implicitHeight + Style.spacing.md * 2

    Text {
      id: exportNote
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.lg
      anchors.rightMargin: Style.spacing.lg
      wrapMode: Text.Wrap
      color: root.subtleText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      text: "For encrypted age bundles, use bak export / bak import in a terminal (not exposed in the bar popup)."
    }
  }
}
