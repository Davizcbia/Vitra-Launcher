// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import ProjectGlass
import ProjectGlass.Native

GlassPane {
    id:instanceCard
    objectName:"canvasNativeCard"
    opacity:macWindowMetrics.nativeGlassDock?0:1
    materialRole:"quickCard"
    // Only quick-download cards are glass. Installed cards are opaque: custom
    // artwork covers the card, default (loader) artwork sits on a solid fill
    // tinted with its colour.
    readonly property bool defaultArtwork:modelData.installed && !modelData.background && !pinned
    // A pinned world or server: its small picture on its own colours (PinFace.qml).
    readonly property bool pinned:modelData.pin===true
    readonly property color artworkTint:defaultArtwork ? macWindowMetrics.artworkTint(appRoot.defaultCardArt(modelData)) || "#80466E41" : "transparent"
    // An opaque tint is the artwork's own background (Forge): used as is;
    // otherwise the tint colours a dark base.
    readonly property color artworkFill: artworkTint.a > 0.99 ? artworkTint : Qt.tint("#1F1F1F", Qt.rgba(artworkTint.r, artworkTint.g, artworkTint.b, 0.45))
    // A custom picture without a base colour (Background › Colour behind
    // the picture › Liquid Glass) sits on the quick cards' glass.
    // Behind a built-in loader icon (Background › Icon background):
    // "" automatic tint, "transparent", Liquid Glass ("glass", tinted with
    // the theme colour "glass-accent" or the icon's colour "glass-icon")
    // or a chosen colour.
    readonly property var placementData: modelData.backgroundPlacement || ({})
    readonly property string iconFill: defaultArtwork ? (placementData.iconFill || "") : ""
    readonly property bool iconGlass: iconFill === "glass"
    // Transparent or glass: no base of its own, so no dark footer shade,
    // no colour glow, and captions in the theme's text colours.
    readonly property bool bareIcon: iconFill === "transparent" || iconGlass
    readonly property color iconBase: iconFill === "" ? artworkFill : bareIcon ? "transparent" : iconFill
    // Tint of a Liquid Glass base: the theme colour or the icon's/picture's.
    readonly property string glassTintMode: glassBase ? (placementData.glassTint || "") : ""
    readonly property color pictureTint: glassTintMode === "artwork" && !defaultArtwork && !!modelData.background
                                         ? (macWindowMetrics.artworkTint(modelData.background) || appRoot.accent) : "transparent"
    readonly property color tintSource: glassTintMode === "accent" ? appRoot.accent : defaultArtwork ? artworkTint : pictureTint
    readonly property real tintStrength: placementData.tintOpacity >= 0 ? placementData.tintOpacity : appRoot.cardGlassTintOpacity
    glassTint: glassTintMode ? Qt.rgba(tintSource.r, tintSource.g, tintSource.b, tintStrength) : "transparent"
    readonly property bool glassBase:modelData.installed && ((!!modelData.background && !!modelData.backgroundPlacement && modelData.backgroundPlacement.color === "glass") || iconGlass)
    liquidGlass:!modelData.installed || glassBase
    surfaceLift:modelData.installed && !glassBase ? 0 : 0.03
    rimColor:modelData.installed && !glassBase ? "transparent" : appRoot.hairline
    // Installed cards draw everything inside one continuous-corner shape
    // (the content clip and the selection ring below): a Rectangle fill or
    // border here has circular corners that do not line up with it.
    color:macWindowMetrics.nativeGlassDock || (modelData.installed && !glassBase) ? "transparent" : appRoot.glassSoft
    edgeGlow:false
    border.width:0
    // The ring is an accent fill under the inset content: a glass card has
    // no opaque content to cover it, so it shows selection like the quick
    // cards (tinted glass).
    readonly property real contentInset: modelData.installed && !glassBase && selectedGlass ? 3 : 0
    // Settings › Layout › Card glass: a frostier centre with a clear rim,
    // dimming over bright backdrops and a legible caption area.
    cardStyle: Qt.vector4d(appRoot.cardGlassFrost, appRoot.cardGlassDimming, appRoot.cardGlassCaption, appRoot.cardGlassBlur)
    // Selected, the card lifts a little on a spring (Apple's selection
    // feedback) and, with Settings › Layout › Selection glow, glows in
    // the accent colour.
    property real lift: selectedGlass && !glassTuning.reducedMotion ? 1 : 0
    Behavior on lift { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 4.2; damping: 0.38; epsilon: 0.002 } }
    // Under a resting finger it gives a little, then its menu opens and it stands out (iPadOS).
    property real held: inputMode.resting === cardPress && !glassTuning.reducedMotion ? (inputMode.lifted ? 0.035 : -0.035) : 0
    Behavior on held { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 5; damping: 0.42; epsilon: 0.001 } }
    scale: 1 + appRoot.selectionLift * lift + held
    required property var modelData
    property bool featured:false
    property bool resizeHovered:false
    // How far the card's bottom-right corner moves per point it grows. A group's cards
    // share one size, so the third card's right edge moves three times as fast as its
    // width; the canvas' first card grows from its centre. Resizing divides by these,
    // or the handle runs away from the pointer (user, 2026-12-12).
    property real cornerGainX:1
    property real cornerGainY:1
    width:240;height:168;radius:appRoot.cardRadius
    selectedGlass:appRoot.selectedCardKeys.indexOf(modelData.key)>=0
    // Ambient glow (installed cards only): a heavily blurred copy of the
    // card's artwork underneath it, so its colours bleed softly past the
    // edges, like album art in Apple Music. The copy is its own hidden
    // item: using the card's content layer as the effect source took that
    // layer over and broke the card's clip and position.
    readonly property bool glowing: modelData.installed && !macWindowMetrics.nativeGlassDock && appRoot.cardGlow > 0.01 && !bareIcon
    // The blur is confined to the effect item's own rectangle, so the
    // canvas is glowMargin larger than the card on every side with the
    // colour only in the middle: the halo fades out completely inside it.
    // (Equal to the card, the glow hid under it; 10 pt larger, it was cut
    // off 10 pt out, which read as an outline.) The blur's faint end reached further still and
    // stopped at a straight line, a box around the card on black: glowFade takes it to
    // nothing before that (user, 2026-12-24). At most the grouped rows' glowPad.
    readonly property real glowMargin: 60
    // (Ultra Performance has neither light.)
    Loader {
        active: !appRoot.ultra
        sourceComponent: Item {
            RectangularShadow {
                // Beneath every card, like the artwork glow.
                parent: instanceCard.parent
                z: -999
                visible: appRoot.selectionGlow && instanceCard.selectedGlass && instanceCard.visible && !macWindowMetrics.nativeGlassDock
                x: instanceCard.x; y: instanceCard.y; width: instanceCard.width; height: instanceCard.height
                scale: instanceCard.scale
                radius: instanceCard.radius
                blur: 30; spread: 2
                color: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, (appRoot.darkMode ? 0.6 : 0.45) * Math.max(0.35, instanceCard.lift))
                opacity: instanceCard.opacity
            }
            // Drawn once and kept, at half the pixels: it is soft, and does not change.
            Still {
                id: glowKept
                // In the card's container beneath every card: as a child it painted over the
                // previous card (z only orders within one card).
                parent: instanceCard.parent
                z: -1000
                wanted: instanceCard.glowing; shown: true
                visible: instanceCard.glowing && instanceCard.visible
                // Follows the card's position and scale.
                x: instanceCard.x - instanceCard.glowMargin; y: instanceCard.y - instanceCard.glowMargin
                width: instanceCard.width + 2 * instanceCard.glowMargin; height: instanceCard.height + 2 * instanceCard.glowMargin
                scale: instanceCard.scale
                opacity: Math.min(1, instanceCard.opacity * appRoot.cardGlow * (appRoot.darkMode ? 1.15 : 0.7))
                pixels: Qt.size(Math.ceil(width * appRoot.glassPixelRatio / 2), Math.ceil(height * appRoot.glassPixelRatio / 2))
                made: JSON.stringify([instanceCard.modelData.background, instanceCard.placementData, instanceCard.defaultArtwork ? String(appRoot.defaultCardArt(instanceCard.modelData)) : "",
                                      String(instanceCard.iconBase), String(instanceCard.artworkTint), instanceCard.radius])
                content: Item {
                    readonly property bool ready: instanceCard.defaultArtwork ? glowIcon.status === Image.Ready || glowIcon.status === Image.Error : glowPin.item ? glowPin.item.ready : glowArtwork.ready
                    Item {
                        id: glowSource
                        anchors.fill: parent
                        // Kept off the screen by glowPicture.hideSource: inside a hidden item the
                        // artwork's own layer would not be drawn.
                        Item {
                            anchors.fill: parent; anchors.margins: instanceCard.glowMargin
                            Rectangle {
                                anchors.fill: parent; radius: instanceCard.radius
                                color: !instanceCard.defaultArtwork ? "transparent" : instanceCard.iconFill !== "" ? instanceCard.iconBase
                                       : instanceCard.artworkTint.a > 0.99 ? instanceCard.artworkTint
                                       : Qt.tint("#1F1F1F", Qt.rgba(instanceCard.artworkTint.r, instanceCard.artworkTint.g, instanceCard.artworkTint.b, 0.6))
                            }
                            Image {
                                id: glowIcon
                                readonly property real iconSize: Math.min(parent.width, parent.height) * 0.55
                                x: (parent.width - iconSize) / 2; y: 10
                                width: iconSize; height: iconSize
                                visible: instanceCard.defaultArtwork
                                source: instanceCard.defaultArtwork ? appRoot.defaultCardArt(instanceCard.modelData) : ""
                                sourceSize: Qt.size(96, 96)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                            }
                            // Custom pictures glow as placed on the card, and in its shape: with
                            // the picture's square corners the glow had them too.
                            CardArtwork {
                                id: glowArtwork
                                anchors.fill: parent
                                layer.enabled: !instanceCard.defaultArtwork; layer.smooth: true
                                layer.effect: ContinuousClip { radius: instanceCard.radius }
                                visible: !instanceCard.defaultArtwork
                                source: !instanceCard.defaultArtwork && !instanceCard.pinned ? instanceCard.modelData.background : ""
                                placement: instanceCard.modelData.backgroundPlacement || ({})
                                edge: 96
                            }
                            Loader {
                                id: glowPin
                                anchors.fill: parent
                                active: instanceCard.pinned
                                layer.enabled: active; layer.smooth: true
                                layer.effect: ContinuousClip { radius: instanceCard.radius }
                                sourceComponent: PinFace { card: instanceCard.modelData; plain: true }
                            }
                        }
                    }
                    ShaderEffectSource { id: glowPicture; sourceItem: glowSource; hideSource: true; visible: false; smooth: true; textureSize: glowKept.pixels }
                    // How much of the glow is left: all of it to 12 pt outside the card, nothing at the edge.
                    Item {
                        id: glowFade
                        anchors.fill: parent
                        visible: false
                        layer.enabled: true; layer.smooth: true; layer.textureSize: glowKept.pixels
                        RectangularShadow {
                            readonly property real reach: 24
                            anchors.fill: parent; anchors.margins: reach
                            radius: instanceCard.radius + reach; blur: reach
                        }
                    }
                    MultiEffect {
                        anchors.fill: parent
                        source: glowPicture
                        maskEnabled: true; maskSource: glowFade; maskThresholdMin: 0.5; maskSpreadAtMin: 1 // 0 to 1 as it is
                        blurEnabled: true; blur: 1.0; blurMax: 40; blurMultiplier: 0.2
                        autoPaddingEnabled: false
                        saturation: 0.4; brightness: 0.12
                    }
                }
            }
        }
    }
    // Selection ring: the card's continuous shape in the accent, showing
    // around the inset content.
    Item {
        anchors.fill:parent
        visible:instanceCard.contentInset > 0
        layer.enabled:visible; layer.smooth:true
        layer.effect:ContinuousClip { radius: instanceCard.radius }
        Rectangle { anchors.fill:parent; color:appRoot.accent }
    }
    // The picture with its footer: drawn once and kept, the photograph goes again.
    Still {
        id: cardFace
        anchors.fill:parent;anchors.margins:instanceCard.contentInset
        pixels: Qt.size(Math.ceil(width * appRoot.glassPixelRatio * appRoot.cardTextureZoom), Math.ceil(height * appRoot.glassPixelRatio * appRoot.cardTextureZoom))
        readonly property real footerTop: Math.max(0,cardCaption.y-instanceCard.contentInset-(instanceCard.defaultArtwork?10:34))
        made: JSON.stringify([instanceCard.modelData.installed, instanceCard.modelData.background, instanceCard.placementData, instanceCard.defaultArtwork ? String(appRoot.defaultCardArt(instanceCard.modelData)) : "",
                              String(instanceCard.iconBase), instanceCard.bareIcon, appRoot.cardCaptionShade, footerTop, cardCaption.height])
        content: cardContent
    }
    ContinuousClip { anchors.fill:cardFace; source:cardFace.picture; radius: Math.max(0, instanceCard.radius-instanceCard.contentInset) }
    Component {
        id: cardContent
        Item {
        readonly property bool ready: !instanceCard.modelData.installed || (pinFace.item ? pinFace.item.ready : instanceCard.defaultArtwork ? cardIcon.status !== Image.Loading : cardPhotograph.ready)
        Item {
            id:cardArtwork;anchors.fill:parent;visible:instanceCard.modelData.installed
            // Opaque base for default (loader) artwork, tinted with its colour.
            Rectangle {
                anchors.fill:parent;visible:instanceCard.defaultArtwork
                color:instanceCard.iconBase
            }
            Image {
                id:cardIcon
                visible:instanceCard.defaultArtwork
                readonly property real iconSize:Math.min(parent.width,parent.height)*0.55
                x:(parent.width-iconSize)/2; y:10
                width:iconSize; height:iconSize
                source:instanceCard.defaultArtwork ? appRoot.defaultCardArt(instanceCard.modelData) : ""
                // Read again once a resize is over, not at each step of it.
                property int pixels:0
                Binding on pixels { when:!appRoot.freeCardDragging;value:Math.ceil(cardIcon.iconSize*2);restoreMode:Binding.RestoreNone }
                sourceSize:Qt.size(pixels,pixels)
                fillMode:Image.PreserveAspectFit
            }
            CardArtwork {
                id:cardPhotograph;largestZoom:appRoot.cardTextureZoom
                anchors.fill:parent;visible:!instanceCard.defaultArtwork
                source:instanceCard.modelData.installed && !instanceCard.defaultArtwork && !instanceCard.pinned ? instanceCard.modelData.background : ""
                placement:instanceCard.modelData.backgroundPlacement || ({})
            }
            Loader { id:pinFace;anchors.fill:parent;active:instanceCard.pinned;sourceComponent:PinFace { card:instanceCard.modelData } }
        }
        // The footer under the name: the card's picture blurred towards the bottom as on
        // the Download cards (shaders/cardfooter.frag; user, 2026-12-12), darkened where
        // it is bright. Strength: Settings › Layout › Caption shade.
        Loader {
            anchors.fill:parent
            sourceComponent:appRoot.ultra ? plainFooter : footer
        }
        Component {
            id:footer
            Item {
                ShaderEffectSource {
                    id:cardPicture;sourceItem:cardArtwork;hideSource:false;visible:false;smooth:true;mipmap:true
                    readonly property real pixels:appRoot.glassPixelRatio*appRoot.cardTextureZoom
                    textureSize:Qt.size(Math.ceil(cardFace.width*pixels),Math.ceil(cardFace.height*pixels))
                }
                ShaderEffect {
                    visible:instanceCard.modelData.installed && !instanceCard.bareIcon
                    // Just above the name; under a picture that fills the card it starts higher.
                    y:cardFace.footerTop
                    width:parent.width;height:Math.max(0,parent.height-y)
                    property size cardSize:Qt.size(parent.width,parent.height)
                    property real startY:y
                    property real shade:appRoot.cardCaptionShade
                    property real texScale:cardPicture.pixels
                    property var picture:cardPicture
                    fragmentShader:"qrc:/pgshaders/cardfooter.frag.qsb"
                }
            }
        }
        // Ultra Performance: the same shade without the blurred picture.
        Component {
            id:plainFooter
            Item {
                Rectangle {
                    visible:instanceCard.modelData.installed && !instanceCard.bareIcon
                    width:parent.width;height:Math.min(parent.height,cardCaption.height+70);anchors.bottom:parent.bottom
                    opacity:Math.min(1,0.75*appRoot.cardCaptionShade)
                    gradient:Gradient { GradientStop { position:0;color:"transparent" } GradientStop { position:0.55;color:"#A6000000" } GradientStop { position:1;color:"#D9000000" } }
                }
            }
        }
    }
    }
    Loader { active:instanceCard.pinned;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:14;sourceComponent:PinBadge { card:instanceCard.modelData } }
    // Glass cards (no opaque content to inset): an accent ring on the
    // card's own continuous contour, as wide as the opaque cards' ring.
    ShaderEffect {
        anchors.fill:parent
        visible:instanceCard.selectedGlass && (!modelData.installed || instanceCard.glassBase) && !macWindowMetrics.nativeGlassDock
        property real radius:instanceCard.radius
        property vector2d surfaceSize:Qt.vector2d(width,height)
        property real ringWidth:3
        property color ringColor:appRoot.accent
        fragmentShader:"qrc:/pgshaders/continuousring.frag.qsb"
    }
    SymbolImage { id:quickCardSymbol;visible:!modelData.installed;x:20;y:16;width:28;height:28;symbol:visible ? "arrow.down" : "";tint:appRoot.accent }
    GlassText { visible:!modelData.installed && quickCardSymbol.status!==Image.Ready;x:20;y:16;text:"↓";color:appRoot.accent;font.pixelSize:28 }
    // A very faint feathered shadow in the shape of the white text (user, 2026-12-12).
    Loader {
        active:!appRoot.ultra;anchors.fill:parent
        sourceComponent:Still {
            shown:true
            visible:modelData.installed && !instanceCard.bareIcon && !macWindowMetrics.nativeGlassDock
            wanted:visible
            opacity:0.55
            pixels:Qt.size(Math.ceil(width*appRoot.glassPixelRatio/2),Math.ceil(height*appRoot.glassPixelRatio/2))
            made:[cardName.text,cardName.font,cardName.fontInfo.pixelSize,cardVersion.text,cardStats.text,cardName.height].join("|")
            content:Item {
                ShaderEffectSource { id:captionShape;sourceItem:captionLayer;hideSource:false;visible:false }
                MultiEffect {
                    anchors.fill:parent
                    source:captionShape;autoPaddingEnabled:false
                    brightness:-1
                    blurEnabled:true;blur:1;blurMax:12
                }
            }
        }
    }
    Item {
        id:captionLayer;anchors.fill:parent
        Column {
            id:cardCaption
            anchors.left:parent.left;anchors.leftMargin:20
            anchors.bottom:parent.bottom;anchors.bottomMargin:18
            // The name has the whole width (the play time shares the version's
            // line only); it shrinks to 14 pt before it is cut short, and the
            // full name shows on hover.
            width:Math.max(60,parent.width-40);spacing:5
            GlassText {
                id:cardName
                width:parent.width;text:modelData.label;textFormat:Text.PlainText;font.bold:true;elide:Text.ElideRight
                font.pixelSize:featured?22:18;fontSizeMode:Text.HorizontalFit;minimumPixelSize:14
                color:!modelData.installed || instanceCard.bareIcon?appRoot.ink:"white"
                ToolTip.delay:500
                HoverHandler {
                    onHoveredChanged: {
                        if(!hovered || !cardName.truncated) { cardName.ToolTip.hide(); return }
                        // A name can come from a stranger's modpack: as rich text it could load pictures.
                        cardName.ToolTip.toolTip.contentItem.textFormat=Text.PlainText
                        cardName.ToolTip.show(cardName.text)
                    }
                }
            }
            GlassText {
                id:cardVersion
                width:Math.max(0,parent.width-(modelData.installed?cardStats.implicitWidth+8:0))
                text:instanceCard.pinned?modelData.version:appRoot.tr(modelData.version);textFormat:Text.PlainText;font.pixelSize:12;elide:Text.ElideRight
                color:!modelData.installed || instanceCard.bareIcon?appRoot.muted:"#DDE6ED"
            }
        }
        GlassText {
            id:cardStats
            visible:modelData.installed
            anchors.right:parent.right;anchors.rightMargin:16
            anchors.bottom:parent.bottom;anchors.bottomMargin:18
            width:Math.min(100,implicitWidth);horizontalAlignment:Text.AlignRight;elide:Text.ElideRight
            text:!instanceCard.pinned?appRoot.playedText(modelData.hours,modelData.launches):modelData.kind==="server"?(modelData.state==="online"?modelData.ping+" ms":""):modelData.gone?"":appRoot.agoText(modelData.played)
            color:instanceCard.bareIcon?appRoot.muted:"#DDE6ED";font.pixelSize:10
        }
    }
    DragHandler {
        target:null;enabled:appRoot.freeCanvasActive && !appRoot.cardSizeEditing;acceptedButtons:Qt.LeftButton
        property real startX:0;property real startY:0
        onActiveChanged:{ if(active){startX=instanceCard.x;startY=instanceCard.y;appRoot.freeCardDragging=true}else appRoot.endCardDrag() }
        // The card can go while it is dragged, and nothing else then ends the drag.
        Component.onDestruction:if(active && appRoot)appRoot.endCardDrag()
        onTranslationChanged:if(active)appRoot.setFreeRect(instanceCard.modelData.key,{x:startX+translation.x/appRoot.zoom,y:startY+translation.y/appRoot.zoom})
    }
    Repeater {
        model:appRoot.cardSizeEditing?(appRoot.freeCanvasActive?["top","bottom","left","right","topleft","topright","bottomleft","bottomright"]:["right","bottom","bottomright"]):[]
        delegate:MouseArea {
            required property string modelData
            objectName:"cardResizeHandle-"+instanceCard.modelData.key+"-"+modelData
            readonly property bool horizontal:modelData==="top" || modelData==="bottom"
            readonly property bool vertical:modelData==="left" || modelData==="right"
            readonly property real handle:12
            // The corner with the white arc: all of the arc, and a little around it, outside
            // the card too (user, 2026-12-12: what can be dragged is what is drawn).
            readonly property bool arc:modelData==="bottomright"
            readonly property real reach:instanceCard.arcExtent+6
            x:arc?instanceCard.width-reach:modelData.indexOf("left")>=0?0:modelData.indexOf("right")>=0?instanceCard.width-handle:handle
            y:arc?instanceCard.height-reach:modelData.indexOf("top")>=0?0:modelData.indexOf("bottom")>=0?instanceCard.height-handle:handle
            width:arc?reach+12:horizontal?Math.max(handle,instanceCard.width-handle*2):handle
            height:arc?reach+12:vertical?Math.max(handle,instanceCard.height-handle*2):handle
            z:arc?21:20;acceptedButtons:Qt.LeftButton;hoverEnabled:true;preventStealing:true
            cursorShape:horizontal?Qt.SizeVerCursor:vertical?Qt.SizeHorCursor:(modelData==="topleft" || modelData==="bottomright")?Qt.SizeFDiagCursor:Qt.SizeBDiagCursor
            property var startRect:({})
            property point startScene:Qt.point(0,0)
            property real sceneScale:1
            onEntered:instanceCard.resizeHovered=true
            onExited:if(!pressed)instanceCard.resizeHovered=false
            onPressed:function(mouse) {
                appRoot.selectCanvasCard(instanceCard.modelData,Qt.NoModifier)
                startRect={x:instanceCard.x,y:instanceCard.y,width:instanceCard.width,height:instanceCard.height}
                startScene=mapToItem(appRoot.contentItem,mouse.x,mouse.y)
                var p=instanceCard.mapToItem(appRoot.contentItem,0,0),q=instanceCard.mapToItem(appRoot.contentItem,instanceCard.width,0)
                sceneScale=Math.max(0.01,Math.abs(q.x-p.x)/instanceCard.width)
                appRoot.freeCardDragging=true
            }
            onPositionChanged:function(mouse) {
                if(!pressed)return
                var point=mapToItem(appRoot.contentItem,mouse.x,mouse.y)
                appRoot.resizeCardFromEdge(instanceCard.modelData.key,startRect,modelData,(point.x-startScene.x)/sceneScale/instanceCard.cornerGainX,(point.y-startScene.y)/sceneScale/instanceCard.cornerGainY)
            }
            onReleased:{instanceCard.resizeHovered=containsMouse;appRoot.endCardDrag()}
            onCanceled:{instanceCard.resizeHovered=false;appRoot.endCardDrag()}
            Component.onDestruction:if(instanceCard){instanceCard.resizeHovered=false;if(pressed && appRoot)appRoot.endCardDrag()}
        }
    }
    // Resize mode: a thick white arc on the card's bottom-right corner, over its edge
    // (and the selection ring), following the continuous corner's own curve.
    readonly property real arcExtent:Math.max(24,Math.min(radius*1.5,width/2,height/2))
    Loader {
        active:appRoot.cardSizeEditing && !macWindowMetrics.nativeGlassDock
        readonly property real pad:12
        width:instanceCard.arcExtent+pad; height:width
        x:instanceCard.width-instanceCard.arcExtent; y:instanceCard.height-instanceCard.arcExtent
        z:19
        scale:instanceCard.resizeHovered ? 1.06 : 1
        Behavior on scale { enabled:!glassTuning.reducedMotion;NumberAnimation { duration:140;easing.type:Easing.OutCubic } }
        sourceComponent: Canvas {
            readonly property real extent:instanceCard.arcExtent
            onExtentChanged:requestPaint()
            onPaint: {
                var ctx=getContext("2d"),e=extent-1.5
                ctx.reset()
                ctx.lineCap="round";ctx.lineJoin="round"
                // |x|^3+|y|^3=1, the contour of ContinuousClip.
                ctx.beginPath()
                for(var i=0;i<=40;i++) {
                    var t=(6+78*i/40)*Math.PI/180
                    var px=e*Math.pow(Math.cos(t),2/3),py=e*Math.pow(Math.sin(t),2/3)
                    if(i)ctx.lineTo(px,py);else ctx.moveTo(px,py)
                }
                // Soft dark edges keep it legible on pale artwork and backgrounds.
                ctx.lineWidth=13;ctx.strokeStyle="rgba(0,0,0,0.10)";ctx.stroke()
                ctx.lineWidth=11;ctx.strokeStyle="rgba(0,0,0,0.16)";ctx.stroke()
                ctx.lineWidth=8.5;ctx.strokeStyle="white";ctx.stroke()
            }
        }
    }
    MouseArea {
        id: cardPress
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        // A controller chooses by going there, and starts the game with its button.
        Pad.quiet: true
        Pad.first: appRoot.focusedCard===instanceCard.modelData.key
        Pad.hint: instanceCard.modelData.installed ? "Launch" : "Download"
        Pad.onEntered: if(appRoot.selectedCardKeys.length<2)appRoot.chooseCard(instanceCard.modelData)
        Pad.onActivated: appRoot.activateCard(instanceCard.modelData)
        onClicked: function(mouse) {
            if(mouse.button===Qt.RightButton) {
                // Not under the finger that asked for it: beside the card.
                var point=inputMode.mouse ? mapToItem(appRoot.contentItem,mouse.x,mouse.y) : appRoot.besideItem(instanceCard)
                appRoot.openCardMenu(modelData,point.x,point.y)
            } else appRoot.selectCanvasCard(modelData,mouse.modifiers)
        }
        onDoubleClicked: function(mouse) {
            if(!appRoot.cardSizeEditing && mouse.button===Qt.LeftButton && !(mouse.modifiers & (Qt.ControlModifier|Qt.MetaModifier|Qt.ShiftModifier)))appRoot.activateCard(modelData)
        }
    }
}
