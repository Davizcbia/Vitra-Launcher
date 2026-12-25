// SPDX-License-Identifier: GPL-3.0-only
import ProjectGlass

AlertSheet {
    property string accountId: ""
    title: appRoot.tr("Remove this saved account?")
    message: { var list = prismBridge.savedAccounts || []; for (var i = 0; i < list.length; i++) if (list[i].id === accountId) return list[i].name; return "" }
    answer: appRoot.tr("Remove"); destructive: true
    onAccepted: { prismBridge.removeSavedAccount(accountId); close() }
}
