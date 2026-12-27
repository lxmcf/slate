#version 330

#shader vertex
in vec3 vertexPosition;
in vec2 vertexTexCoord;
in vec4 vertexColor;

uniform mat4 mvp;

out vec2 fragTexCoord;
out vec4 fragColor;

void main() {
    fragTexCoord = vertexTexCoord;
    fragColor = vertexColor;
    gl_Position = mvp * vec4(vertexPosition, 1.0);
}

#shader fragment
in vec2 fragTexCoord;
in vec4 fragColor;

uniform sampler2D texture0;
uniform vec4 colDiffuse;

uniform vec2 resolution = vec2(1280.0, 800.0);
uniform vec4 vignetteColour = vec4(0.0, 0.0, 0.0, 1.0);
uniform float radius = 0.55;
uniform float softness = 0.40;
uniform float intensity = 0.75;

out vec4 finalColor;

void main() {
    vec4 base = texture(texture0, fragTexCoord) * colDiffuse * fragColor;

    vec2 centred = fragTexCoord - vec2(0.5);
    float aspect = resolution.x / max(resolution.y, 1.0);
    centred.x *= aspect;

    float maxDistance = length(vec2(0.5 * aspect, 0.5));
    float distanceFromCentre = length(centred) / max(maxDistance, 0.0001);

    float factor = smoothstep(radius, radius + max(softness, 0.001), distanceFromCentre) * clamp(intensity, 0.0, 1.0);
    vec3 mixed = mix(base.rgb, vignetteColour.rgb, factor * vignetteColour.a);

    finalColor = vec4(mixed, base.a);
}
