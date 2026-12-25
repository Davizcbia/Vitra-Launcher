// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Memory and Java: the memory a game gets.
Column {
    property alias caption: settingsCaptionMemory
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14 }
    SettingsCaption { id: settingsCaptionMemory; text: appRoot.tr("Memory and Java") }
    SettingsSection {
        SettingsRow {
            symbol: "memorychip"; tileColor: "#30D158"; title: appRoot.tr("Maximum memory")
            value: appRoot.clampMemory(appRoot.globalMemoryMiB) + appRoot.tr(" MiB")
        }
        SettingsBlock {
            last: !prismBridge.memoryOptimizerAvailable
            MemoryAllocation {
                width: parent.width; allocation: appRoot.globalMemoryMiB
                onCommitted: function(value) { appRoot.globalMemoryMiB = value }
            }
            GlassText { width: parent.width; wrapMode: Text.Wrap; text: appRoot.memoryStatus; color: appRoot.muted; font.pixelSize: 12 }
        }
        // Windows: free memory before the game starts (MemoryOptimizer.h).
        SettingsRow {
            visible: !!prismBridge.memoryOptimizerAvailable
            symbol: "sparkles"; tileColor: "#64D2FF"; title: appRoot.tr("Optimize memory before launching")
            GlassSwitch { checked: appRoot.optimizeMemoryBeforeLaunch; onToggled: appRoot.optimizeMemoryBeforeLaunch = checked }
        }
        SettingsRow {
            visible: !!prismBridge.memoryOptimizerAvailable
            symbol: "memorychip"; tileColor: "#8E8E93"; title: appRoot.tr("Optimize memory now"); last: true
            GroupButton {
                text: prismBridge.optimizingMemory ? appRoot.tr("Optimizing…") : appRoot.tr("Optimize Now")
                enabled: !prismBridge.optimizingMemory
                onClicked: prismBridge.optimizeMemory()
            }
        }
    }
    SettingsCaption {
        visible: !!prismBridge.memoryOptimizerAvailable
        text: (prismBridge.optimizingMemory || prismBridge.status.indexOf(appRoot.tr("Memory optimized · freed %1 MB").split("%1")[0]) === 0
               || prismBridge.status === appRoot.tr("Full memory optimization needs administrator permission.") ? prismBridge.status + "\n" : "")
              + appRoot.tr("Before launching, memory held by your other apps is freed without an administrator prompt. Optimize Now also clears the system file cache and asks for administrator permission.")
    }
}
