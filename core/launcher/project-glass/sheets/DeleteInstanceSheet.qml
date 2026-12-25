// SPDX-License-Identifier: GPL-3.0-only
import ProjectGlass

AlertSheet {
    title: appRoot.tr("Delete this instance?")
    message: String(appRoot.deletionKeys[0]).indexOf("prism:") === 0 ? appRoot.tr("“%1” goes to the Recycle Bin with its worlds, mods and settings.").replace("%1", (appRoot.instanceRecord(appRoot.deletionKeys[0]) || { label: "" }).label)
             : appRoot.tr("The Quick Download card is hidden. “Show Quick Download cards” brings it back.")
    answer: appRoot.tr("Delete"); destructive: true
    onAccepted: { close(); appRoot.deleteInstances(appRoot.deletionKeys) }
}
