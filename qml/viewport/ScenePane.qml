import QtQuick
import QtQuick3D
import "../js/theme.js" as Ui

// Read-only orthographic companion view for the 2/4-pane layouts. It renders
// the same Editor scene as the main viewport so selection, materials and
// topology edits stay synchronized.
Item {
    id: root
    property var editor: null
    property string viewMode: "top" // top | front | left
    property string viewTitle: viewMode === "top" ? qsTr("顶视图")
                            : viewMode === "front" ? qsTr("前视图")
                            : qsTr("左视图")
    clip: true

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.lighter(root.editor ? root.editor.backgroundColor : "#15191F", 1.28) }
            GradientStop { position: 0.55; color: root.editor ? root.editor.backgroundColor : "#15191F" }
            GradientStop { position: 1.0; color: Qt.darker(root.editor ? root.editor.backgroundColor : "#15191F", 1.6) }
        }
    }

    View3D {
        anchors.fill: parent
        camera: orthoCamera

        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.Medium
            tonemapMode: SceneEnvironment.TonemapModeFilmic
            aoEnabled: true
            aoStrength: 40
            specularAAEnabled: true
            depthPrePassEnabled: true
        }

        PerspectiveCamera {
            id: orthoCamera
            property vector3d targetPoint: root.editor ? root.editor.cameraTarget
                                                       : Qt.vector3d(0, 1, 0)
            property real viewDistance: root.editor ? root.editor.cameraDistance * 2.2 : 13
            position: {
                var target = targetPoint
                if (root.viewMode === "top")
                    return Qt.vector3d(target.x, target.y + viewDistance,
                                       target.z + 0.005)
                if (root.viewMode === "front")
                    return Qt.vector3d(target.x, target.y, target.z + viewDistance)
                return Qt.vector3d(target.x - viewDistance, target.y, target.z)
            }
            fieldOfView: 24
            clipNear: 0.03
            clipFar: 600
            function updateLook() { lookAt(targetPoint) }
            onPositionChanged: updateLook()
            onTargetPointChanged: updateLook()
            Component.onCompleted: updateLook()
        }

        DirectionalLight {
            eulerRotation: Qt.vector3d(-42, -27, 0)
            color: "#FFF0D6"
            brightness: 1.05 * (root.editor ? root.editor.keyLightIntensity
                                              * root.editor.exposure : 1)
            castsShadow: false
        }
        DirectionalLight {
            eulerRotation: Qt.vector3d(-24, 138, 0)
            color: "#8EAAD2"
            brightness: 0.55 * (root.editor ? root.editor.exposure : 1)
            castsShadow: false
        }
        PointLight {
            position: Qt.vector3d(-3.6, 3.2, -2.8)
            color: "#D9A969"
            brightness: 0.8 * (root.editor ? root.editor.exposure : 1)
            quadraticFade: 1.4
        }

        GroundPlane { editor: root.editor }
        MeshLayer { editor: root.editor }
    }

    Rectangle {
        x: 9
        y: 9
        height: 25
        width: label.implicitWidth + 18
        radius: 6
        color: Ui.alpha(Ui.surfaceRaised, 0.86)
        border.width: 1
        border.color: Ui.alpha("#FFFFFF", 0.07)
        Text {
            id: label
            anchors.centerIn: parent
            text: root.viewTitle + " · " + qsTr("同步")
            color: Ui.textSecondary
            font.family: Ui.fontFamily
            font.pixelSize: 9
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 1
        border.color: Ui.borderSoft
    }
}
