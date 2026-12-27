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
uniform float intensity = 3.0;
uniform float falloff = 1.0;

out vec4 finalColor;

void main() {
    vec2 texelSize = 1.0 / max(resolution, vec2(1.0));
    vec2 centred = fragTexCoord - vec2(0.5);
    float centredLength = length(centred);

    float radialScale = mix(1.0, centredLength * 2.0, clamp(falloff, 0.0, 2.0));
    vec2 direction = (falloff > 0.001 && centredLength > 0.0001) ? (centred / centredLength) : vec2(1.0, 0.0);
    vec2 offset = direction * texelSize * intensity * radialScale;

    float red = texture(texture0, clamp(fragTexCoord + offset, vec2(0.0), vec2(1.0))).r;
    vec4 centreSample = texture(texture0, fragTexCoord);
    float blue = texture(texture0, clamp(fragTexCoord - offset, vec2(0.0), vec2(1.0))).b;

    finalColor = vec4(red, centreSample.g, blue, centreSample.a) * colDiffuse * fragColor;
}
