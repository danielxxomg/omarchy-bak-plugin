import QtQuick
import QtTest
import "../../views"
import "../../components"

Item {
  id: host
  width: 480
  height: 640

  TestCase {
    id: tc
    name: "ViewsAndConfirmTests"
    width: 480
    height: 640
    when: windowShown

  Component {
    id: mockServiceComp
    QtObject {
      property bool bakMissing: false
      property bool busy: false
      property bool includeCredentials: false
      property string includeCredentialsEnabledAt: ""
      property string storeMode: "0700"
      property bool schedulerInstalled: false
      property bool schedulerEnabled: false
      property string schedulerBackend: ""
      property int schedulerIntervalSeconds: 0
      property string schedulerLastRunAt: ""
      property bool schedulerQuietNote: false
      property var configData: ({
        loaded: true,
        includeCredentials: false,
        includeCredentialsEnabledAt: "",
        debounceSeconds: 60,
        volatileDebounceSeconds: 900,
        symlinkPolicy: "platform-default"
      })
      property var scheduleData: ({
        loaded: true,
        backend: "systemd-user",
        installed: false,
        enabled: false,
        intervalSeconds: 0
      })
      property var hookData: ({ loaded: true, snippets: [] })
      property int configSaveSeq: 0
      property var lastConfigSave: null
      property string lastError: ""
      property string lastErrorCode: ""
      property string lastErrorHint: ""
      property var pendingAction: null
      property var lastPreviewContext: null
      property bool nextSetResult: true

      function setConfigValue(key, val) {
        if (!nextSetResult) return false
        configSaveSeq += 1
        return true
      }
    }
  }

  Component {
    id: configViewComp
    ConfigView {}
  }

  Component {
    id: confirmComp
    ConfirmOverlay {}
  }

  function findByRole(item, role) {
    if (!item) return null
    if (item.Accessible && item.Accessible.role === role) return item
    const kids = item.children || []
    for (let i = 0; i < kids.length; i++) {
      const found = findByRole(kids[i], role)
      if (found) return found
    }
    return null
  }

  function findButtonByText(item, label) {
    if (!item) return null
    if (item.text === label && typeof item.clicked === "function") return item
    const kids = item.children || []
    for (let i = 0; i < kids.length; i++) {
      const found = findButtonByText(kids[i], label)
      if (found) return found
    }
    return null
  }

  function findTextContaining(item, needle) {
    if (!item) return false
    if (typeof item.text === "string" && item.text.indexOf(needle) !== -1) return true
    const kids = item.children || []
    for (let i = 0; i < kids.length; i++) {
      if (findTextContaining(kids[i], needle)) return true
    }
    return false
  }

  function test_configViewNoFalseSavedNoticeAndUnrelatedError() {
    const svc = createTemporaryObject(mockServiceComp, tc)
    const view = createTemporaryObject(configViewComp, tc, { service: svc, width: 400 })
    verify(view !== null)

    view.debounceDraft = 120
    view.debounceDirty = true
    view.applyDebounce("debounce_seconds", null, 120)
    const pendingSeq = view.pendingSaveSeq
    compare(pendingSeq, 1)
    compare(view.savedNoticeKey, "")
    compare(view.debounceDirty, true)

    // In-flight config-show returning old value must not trigger false "Saved".
    svc.configData = {
      loaded: true,
      includeCredentials: false,
      includeCredentialsEnabledAt: "",
      debounceSeconds: 45,
      volatileDebounceSeconds: 900,
      symlinkPolicy: "platform-default"
    }
    compare(view.savedNoticeKey, "")
    compare(view.pendingSaveSeq, pendingSeq)

    // Unrelated error (e.g. background status poll) must not clear pending save.
    svc.lastError = "background poll failed"
    compare(view.pendingSaveSeq, pendingSeq)
    compare(view.pendingSaveKey, "debounce_seconds")

    // Real config-set completion with returned value sets saved notice.
    svc.lastConfigSave = { seq: pendingSeq, ok: true, key: "debounce_seconds", value: "120" }
    compare(view.savedNoticeKey, "debounce_seconds")
    compare(view.savedNoticeValue, "120")
    compare(view.debounceDirty, false)
    compare(view.pendingSaveSeq, 0)
  }

  function test_confirmOverlayAccessibleCheckbox() {
    const svc = createTemporaryObject(mockServiceComp, tc)
    const overlay = createTemporaryObject(confirmComp, tc, { service: svc, mode: "creds", width: 400 })
    verify(overlay !== null)

    const ackBox = findByRole(overlay, Accessible.CheckBox)
    verify(ackBox !== null)
    compare(ackBox.Accessible.checked, false)
    verify(String(ackBox.Accessible.name).length > 0)
    compare(overlay.canConfirm, false)

    ackBox.Accessible.pressAction()
    compare(ackBox.Accessible.checked, true)
    compare(overlay.credsAckChecked, true)
    compare(overlay.canConfirm, true)
  }

  function test_confirmOverlayScheduleBackendLabel() {
    const svc = createTemporaryObject(mockServiceComp, tc)
    svc.scheduleData = { loaded: true, backend: "launchd", installed: false, enabled: false, intervalSeconds: 0 }
    const overlay = createTemporaryObject(confirmComp, tc, {
      service: svc,
      mode: "schedule-install",
      scheduleInterval: "30m",
      width: 400
    })
    verify(findTextContaining(overlay, "launchd"))
    verify(!findTextContaining(overlay, "systemd"))

    svc.scheduleData = { loaded: true, backend: "task-scheduler", installed: false, enabled: false, intervalSeconds: 0 }
    verify(findTextContaining(overlay, "Task Scheduler"))

    svc.scheduleData = { loaded: true, backend: "systemd-user", installed: false, enabled: false, intervalSeconds: 0 }
    verify(findTextContaining(overlay, "systemd"))
  }

  function test_confirmOverlayRerunPreviewVisibilityAndSignal() {
    const svc = createTemporaryObject(mockServiceComp, tc)
    let rerunCount = 0
    const overlay = createTemporaryObject(confirmComp, host, {
      service: svc,
      mode: "restore",
      width: 400
    })
    overlay.rerunPreviewRequested.connect(function() { rerunCount += 1 })

    // No preview context -> Re-run preview hidden.
    const rerunBtn = findButtonByText(overlay, "Re-run preview")
    verify(rerunBtn !== null)
    compare(rerunBtn.visible, false)

    // TOKEN_EXPIRED with preserved context -> Re-run preview visible & emits signal.
    svc.lastErrorCode = "TOKEN_EXPIRED"
    svc.lastPreviewContext = { command: "restore", snapId: "snap_a", paths: [] }
    verify(overlay.needsRerunPreview)
    tryCompare(rerunBtn, "visible", true, 500)
    rerunBtn.clicked()
    compare(rerunCount, 1)

    // Valid preview token (5 minutes ahead to stay within 32-bit int seconds) -> Re-run preview hidden again.
    svc.lastErrorCode = ""
    svc.pendingAction = {
      command: "restore",
      phase: "preview",
      targetSnapshotId: "snap_a",
      confirmToken: "ctok_0123456789abcdef",
      expiresAt: new Date(Date.now() + 300000).toISOString(),
      files: [],
      warnings: []
    }
    compare(overlay.needsRerunPreview, false)
    compare(rerunBtn.visible, false)
  }
  }
}
