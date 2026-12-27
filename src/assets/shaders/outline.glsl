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
uniform vec4 outlineColour = vec4(1.0, 1.0, 1.0, 1.0);
uniform float thickness = 1.0;
uniform float alphaThreshold = 0.1;

out vec4 finalColor;

void main() {
    vec4 base = texture(texture0, fragTexCoord) * colDiffuse * fragColor;
    if (base.a > alphaThreshold || thickness <= 0.001) {
        finalColor = base;
        return;
    }

    vec2 stepSize = thickness / max(resolution, vec2(1.0));
    float maxNeighbourAlpha = 0.0;

    maxNeighbourAlpha = max(maxNeighbourAlpha, texture(texture0, fragTexCoord + vec2(stepSize.x, 0.0)).a);
    maxNeighbourAlpha = max(maxNeighbourAlpha, texture(texture0, fragTexCoord + vec2(-stepSize.x, 0.0)).a);
    maxNeighbourAlpha = max(maxNeighbourAlpha, texture(texture0, fragTexCoord + vec2(0.0, stepSize.y)).a);
    maxNeighbourAlpha = max(maxNeighbourAlpha, texture(texture0, fragTexCoord + vec2(0.0, -stepSize.y)).a);
    maxNeighbourAlpha = max(maxNeighbourAlpha, texture(texture0, fragTexCoord + vec2(stepSize.x, stepSize.y)).a);
    maxNeighbourAlpha = max(maxNeighbourAlpha, texture(texture0, fragTexCoord + vec2(-stepSize.x, stepSize.y)).a);
    maxNeighbourAlpha = max(maxNeighbourAlpha, texture(texture0, fragTexCoord + vec2(stepSize.x, -stepSize.y)).a);
    maxNeighbourAlpha = max(maxNeighbourAlpha, texture(texture0, fragTexCoord + vec2(-stepSize.x, -stepSize.y)).a);

    if (maxNeighbourAlpha > alphaThreshold) {
        finalColor = outlineColour * colDiffuse * fragColor;
    } else {
        finalColor = base;
    }
}
