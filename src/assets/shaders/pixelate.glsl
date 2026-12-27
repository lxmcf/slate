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
uniform float pixelSize = 4.0;

out vec4 finalColor;

void main() {
    if (pixelSize <= 1.0) {
        finalColor = texture(texture0, fragTexCoord) * colDiffuse * fragColor;
        return;
    }

    vec2 safeResolution = max(resolution, vec2(1.0));
    vec2 gridCount = max(safeResolution / pixelSize, vec2(1.0));
    vec2 snappedUV = (floor(fragTexCoord * gridCount) + 0.5) / gridCount;

    finalColor = texture(texture0, snappedUV) * colDiffuse * fragColor;
}
