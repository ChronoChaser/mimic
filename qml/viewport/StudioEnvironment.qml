import QtQuick
import QtQuick3D
import "../theme"

SceneEnvironment {
    id: root
    required property var editor
    readonly property color stageColor: Ui.stage(editor ? editor.backgroundColor : "#15191F")
    backgroundMode: SceneEnvironment.Transparent
    antialiasingMode: SceneEnvironment.MSAA
    antialiasingQuality: SceneEnvironment.High
    tonemapMode: SceneEnvironment.TonemapModeFilmic
    aoEnabled: root.editor ? root.editor.ambientOcclusion : true
    aoStrength: 58
    aoDistance: 2.2
    aoSoftness: 42
    aoBias: 0.08
    aoSampleRate: 2
    aoDither: true
    specularAAEnabled: true
    depthPrePassEnabled: true
    fog: Fog {
        enabled: true
        color: Ui.plainStage ? root.stageColor : Qt.darker(root.stageColor, 1.4)
        density: 1.0
        depthEnabled: true
        depthNear: 10
        depthFar: 42
        depthCurve: 1.0
    }
}
