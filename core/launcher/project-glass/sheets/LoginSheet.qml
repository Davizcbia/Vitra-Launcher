// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

LazySheet {
    id: loginPopup
    readonly property string addedStatus: appRoot.tr("Microsoft account added")
    Connections {
        target: prismBridge
        function onChanged() {
            if (!prismBridge.signingIn && loginPopup.visible && prismBridge.status===loginPopup.addedStatus) loginPopup.close()
        }
    }
    width: Math.min(540,appRoot.width-40); height: Math.min(appRoot.height-40,contentItem.implicitHeight+48)
    closePolicy: Popup.NoAutoClose
    // macOS sign-in sheet. Everything shares one left edge: title, QR,
    // status; the steps and code field form a second column beside the
    // QR. Trailing buttons, default action last. A finished attempt hides
    // the now-stale code.
    property bool codeCopied: false
    Timer { id: codeCopiedTimer; interval: 1500; onTriggered: loginPopup.codeCopied=false }
    readonly property bool waitingForCode: prismBridge.signingIn && !!prismBridge.loginCode
    readonly property bool failed: !prismBridge.signingIn && prismBridge.status!==addedStatus
    body:Column {spacing:20
        Column {
            width:parent.width;spacing:4
            GlassText {width:parent.width;text:appRoot.tr("Sign in with Microsoft");color:appRoot.ink;font.pixelSize:22;font.bold:true}
            GlassText {width:parent.width;text:appRoot.tr("Use the Microsoft account that owns Minecraft.");color:appRoot.muted;font.pixelSize:14;wrapMode:Text.Wrap}
        }
        RowLayout {
            visible:loginPopup.waitingForCode
            width:parent.width;spacing:22
            RoundedPanel {
                Layout.preferredWidth:156;Layout.preferredHeight:156;Layout.alignment:Qt.AlignTop
                radius:12;color:"white"
                rimWidth:appRoot.darkMode?0:1;rimColor:"#1A000000"
                Image {anchors.fill:parent;anchors.margins:10;source:loginPopup.waitingForCode ? prismBridge.loginQr : "";fillMode:Image.PreserveAspectFit;smooth:false}
            }
            Column {
                Layout.fillWidth:true;Layout.alignment:Qt.AlignTop;spacing:14
                LoginStep {number:"1";text:appRoot.tr("Scan the QR code with your phone, or choose Open Microsoft.")}
                LoginStep {number:"2";text:appRoot.tr("Enter this code, then approve the sign-in.")}
                RoundedPanel {
                    width:parent.width;height:54
                    radius:12;color:appRoot.darkMode?"#1AFFFFFF":"#0D000000"
                    rimWidth:1;rimColor:appRoot.darkMode?"#14FFFFFF":"#0D000000"
                    GlassText {
                        x:16;anchors.verticalCenter:parent.verticalCenter
                        text:prismBridge.loginCode || "";color:appRoot.ink
                        font.family:"Consolas";font.pixelSize:24;font.bold:true;font.letterSpacing:3
                    }
                    Rectangle {
                        anchors.right:parent.right;anchors.rightMargin:10;anchors.verticalCenter:parent.verticalCenter
                        width:copyCodeLabel.implicitWidth+24;height:30;radius:15
                        color:copyCodeTap.pressed?(appRoot.darkMode?"#33FFFFFF":"#26000000"):copyCodeHover.hovered?(appRoot.darkMode?"#24FFFFFF":"#1A000000"):(appRoot.darkMode?"#14FFFFFF":"#0D000000")
                        Accessible.role:Accessible.Button;Accessible.name:appRoot.tr("Copy code")
                        GlassText {id:copyCodeLabel;anchors.centerIn:parent;text:loginPopup.codeCopied?appRoot.tr("Copied"):appRoot.tr("Copy");color:loginPopup.codeCopied?appRoot.accent:appRoot.ink;font.pixelSize:12;font.bold:true}
                        HoverHandler {id:copyCodeHover;cursorShape:Qt.PointingHandCursor}
                        TapHandler {id:copyCodeTap;onTapped:{prismBridge.copyLoginCode();loginPopup.codeCopied=true;codeCopiedTimer.restart()}}
                    }
                }
            }
        }
        // One footer line: spinner and status from the shared left edge,
        // buttons trailing. The raw step text is replaced while waiting
        // for approval. Hidden items take no space in the layout.
        RowLayout {
            width:parent.width;spacing:10
            Item {
                id:loginSpinner
                visible:prismBridge.signingIn
                Layout.preferredWidth:14;Layout.preferredHeight:14
                Canvas {
                    anchors.fill:parent
                    onPaint:{var c=getContext("2d");c.reset();c.lineWidth=2;c.lineCap="round";c.strokeStyle=appRoot.muted;c.beginPath();c.arc(7,7,5.5,0,Math.PI*1.5);c.stroke()}
                    RotationAnimator on rotation {from:0;to:360;duration:900;loops:Animation.Infinite;running:loginSpinner.visible}
                }
            }
            GlassText {
                Layout.fillWidth:true
                text:loginPopup.waitingForCode?appRoot.tr("Waiting for approval in your browser…"):prismBridge.status
                wrapMode:Text.Wrap;font.pixelSize:13
                color:loginPopup.failed?"#FF6961":appRoot.muted
            }
            ConnectionButton {text:prismBridge.signingIn?appRoot.tr("Cancel"):appRoot.tr("Close");onClicked:{prismBridge.cancelSignIn();loginPopup.close()}}
            ConnectionButton {
                primary:true
                text:prismBridge.signingIn?appRoot.tr("Open Microsoft"):appRoot.tr("Try Again")
                enabled:prismBridge.signingIn?!!prismBridge.loginUrl:true
                onClicked:if(prismBridge.signingIn)Qt.openUrlExternally(prismBridge.loginUrl);else prismBridge.signIn()
            }
        }
    }
}
