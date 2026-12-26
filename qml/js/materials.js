.pragma library

// Presets retain PBR fallback values for interchange.
function toon(id, name, color, shadow, threshold, softness, rim) {
    return { id: id, name: name, shader: "toon", color: color, shadowTint: shadow,
             threshold: threshold, softness: softness, rim: rim, roughness: 0.8 }
}

var PRESETS = [
    toon("animeSkin", qsTr("日系 · 桃色肌肤"), "#FFDBC7", "#F69B99", 0.18, 0.045, 0.08),
    toon("animeHair", qsTr("日系 · 紫藤发色"), "#8974CF", "#8654A3", 0.35, 0.018, 0.48),
    toon("celBlue", qsTr("赛璐璐 · 绀蓝制服"), "#4565A3", "#565183", 0.28, 0.008, 0.24),
    toon("pastelMint", qsTr("柔彩 · 薄荷绿"), "#8EE3C6", "#84B7CF", 0.22, 0.25, 0.16),
    { id: "walnut", name: qsTr("胡桃木"), color: "#7A4A32", roughness: 0.56,
      metalness: 0.0, opacity: 1.0, emissive: 0.0, emissiveColor: "#000000" },
    { id: "darkWood", name: qsTr("深色木"), color: "#4D2E23", roughness: 0.62,
      metalness: 0.0, opacity: 1.0, emissive: 0.0, emissiveColor: "#000000" },
    { id: "brass", name: qsTr("黄铜"), color: "#C89545", roughness: 0.28,
      metalness: 0.58, opacity: 1.0, emissive: 0.0, emissiveColor: "#000000" },
    { id: "gold", name: qsTr("黄金"), color: "#E4B54F", roughness: 0.22,
      metalness: 0.52, opacity: 1.0, emissive: 0.0, emissiveColor: "#000000" },
    { id: "clay", name: qsTr("陶土"), color: "#C48D68", roughness: 0.7,
      metalness: 0.0, opacity: 1.0, emissive: 0.0, emissiveColor: "#000000" },
    { id: "jade", name: qsTr("青玉"), color: "#5E9C83", roughness: 0.28,
      metalness: 0.05, opacity: 0.88, emissive: 0.0, emissiveColor: "#000000" },
    { id: "graphite", name: qsTr("石墨"), color: "#3A414A", roughness: 0.36,
      metalness: 0.4, opacity: 1.0, emissive: 0.0, emissiveColor: "#000000" },
    { id: "ivory", name: qsTr("象牙"), color: "#E6DCC3", roughness: 0.5,
      metalness: 0.0, opacity: 1.0, emissive: 0.0, emissiveColor: "#000000" },
    { id: "ember", name: qsTr("余烬"), color: "#E08B45", roughness: 0.4,
      metalness: 0.1, opacity: 1.0, emissive: 0.7, emissiveColor: "#F2A347" },
    { id: "mimicEye", name: qsTr("宝箱怪之眼"), color: "#F0C969", roughness: 0.18,
      metalness: 0.15, opacity: 1.0, emissive: 1.4, emissiveColor: "#F6C966" }
]

function byId(id) {
    for (var i = 0; i < PRESETS.length; ++i) {
        if (PRESETS[i].id === id)
            return PRESETS[i]
    }
    return null
}

function unit(value, fallback) {
    return typeof value === "number" && isFinite(value) ? Math.max(0, Math.min(1, value)) : fallback
}

function clone(material) {
    return {
        shader: material.shader === "toon" ? "toon" : "pbr",
        shadowTint: typeof material.shadowTint === "string" && /^#[0-9a-fA-F]{6}$/.test(material.shadowTint)
                    ? material.shadowTint : "#987EAF",
        threshold: unit(material.threshold, 0.25),
        softness: unit(material.softness, 0.03),
        rim: unit(material.rim, 0.15),
        color: material.color || "#C48D68",
        roughness: material.roughness === undefined ? 0.55 : material.roughness,
        metalness: material.metalness === undefined ? 0.0 : material.metalness,
        opacity: material.opacity === undefined ? 1.0 : material.opacity,
        emissive: material.emissive === undefined ? 0.0 : material.emissive,
        emissiveColor: material.emissiveColor || "#000000",
        texture: material.texture || "",
        preset: material.preset || ""
    }
}

function fromPreset(id) {
    var preset = byId(id)
    if (!preset)
        return defaultMaterial()
    var result = clone(preset)
    result.preset = preset.id
    return result
}

function defaultMaterial() {
    return fromPreset("clay")
}
