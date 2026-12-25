import QtQuick3D

SceneEnvironment {
    id: root
    required property var editor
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
        color: root.editor ? Qt.darker(root.editor.backgroundColor, 1.4) : "#101419"
        density: 1.0
        depthEnabled: true
        depthNear: 10
        depthFar: 42
        depthCurve: 1.0
    }
}
