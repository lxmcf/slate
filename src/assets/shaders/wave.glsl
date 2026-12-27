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

uniform float time = 0.0;
uniform vec2 amplitude = vec2(0.01, 0.01);
uniform vec2 frequency = vec2(20.0, 20.0);
uniform vec2 speed = vec2(3.0, 2.5);

out vec4 finalColor;

void main() {
    vec2 uv = fragTexCoord;
    uv.x += sin(fragTexCoord.y * frequency.y + time * speed.x) * amplitude.x;
    uv.y += cos(fragTexCoord.x * frequency.x + time * speed.y) * amplitude.y;

    finalColor = texture(texture0, clamp(uv, vec2(0.0), vec2(1.0))) * colDiffuse * fragColor;
}
