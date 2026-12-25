// Keep the shadow palette independent of the number of fill lights.
void MAIN()
{
    vec3 albedo = baseTint.rgb;
    if (hasMap)
        albedo = pow(texture(colorMap, UV0).rgb, vec3(2.2));
    BASE_COLOR = vec4(albedo, alphaValue);
    float edge = 1.0 - clamp(dot(NORMAL, VIEW_VECTOR), 0.0, 1.0);
    EMISSIVE_COLOR = glow + albedo * 0.68 * shadeTint.rgb
                     + rimStrength * smoothstep(0.54, 0.86, edge)
                     * mix(albedo, vec3(1.0), 0.35);
}

void AMBIENT_LIGHT()
{
    // Shadow tint is applied once in MAIN, including textured surfaces.
}

float celBand(float cosine)
{
    float width = max(0.001, max(0.5 * fwidth(cosine), bandSoftness));
    return smoothstep(bandThreshold - width, bandThreshold + width, cosine);
}

void DIRECTIONAL_LIGHT()
{
    DIFFUSE += BASE_COLOR.rgb * LIGHT_COLOR * SHADOW_CONTRIB * celBand(dot(NORMAL, TO_LIGHT_DIR))
               * (vec3(1.0) - 0.58 * shadeTint.rgb);
}

void POINT_LIGHT()
{
    DIFFUSE += BASE_COLOR.rgb * LIGHT_COLOR * SHADOW_CONTRIB * LIGHT_ATTENUATION
               * celBand(dot(NORMAL, TO_LIGHT_DIR));
}

void SPECULAR_LIGHT()
{
    // The rim replaces the PBR highlight.
}
