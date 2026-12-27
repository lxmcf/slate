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
uniform vec2 direction = vec2(1.0, 1.0);
uniform float radius = 4.0;

out vec4 finalColor;

void main() {
    if (radius <= 0.001) {
        finalColor = texture(texture0, fragTexCoord) * colDiffuse * fragColor;
        return;
    }

    vec2 texelSize = 1.0 / max(resolution, vec2(1.0));
    vec2 stepScale = texelSize * radius * direction;

    const vec2 offsets[12] = vec2[](
            vec2(-0.326212, -0.405805), vec2(-0.840144, -0.073580),
            vec2(-0.695914, 0.457137), vec2(-0.203345, 0.620716),
            vec2(0.962340, -0.194983), vec2(0.473434, -0.480026),
            vec2(0.519456, 0.767022), vec2(0.185461, -0.893124),
            vec2(0.507431, 0.064425), vec2(0.896420, 0.412458),
            vec2(-0.321940, -0.932615), vec2(-0.791559, -0.597705)
        );

    vec4 sum = texture(texture0, fragTexCoord);
    for (int i = 0; i < 12; i++) {
        vec2 sampleUV = clamp(fragTexCoord + offsets[i] * stepScale, vec2(0.0), vec2(1.0));
        sum += texture(texture0, sampleUV);
    }

    finalColor = (sum / 13.0) * colDiffuse * fragColor;
}
