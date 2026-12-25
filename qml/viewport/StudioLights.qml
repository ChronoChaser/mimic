import QtQuick3D

Node {
    id: root
    required property var editor

    DirectionalLight {
        eulerRotation: Qt.vector3d(-42, -27, 0)
        color: "#FFF0D6"
        brightness: 1.12 * (root.editor ? root.editor.keyLightIntensity
                                         * root.editor.exposure : 1)
        castsShadow: root.editor ? root.editor.shadows : true
        shadowMapFar: 30
        shadowFactor: 55
        shadowBias: 0.02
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

    DirectionalLight {
        eulerRotation: Qt.vector3d(-18, 3, 0)
        color: "#FFF2DE"
        brightness: 0.22 * (root.editor ? root.editor.exposure : 1)
        castsShadow: false
    }
}
