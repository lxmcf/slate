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
uniform float curvature = 0.15;
uniform float scanlineIntensity = 0.25;
uniform float aberration = 1.0;
uniform float vignetteIntensity = 0.35;

out vec4 finalColor;

void main() {
    vec2 uv = fragTexCoord * 2.0 - 1.0;
    if (curvature > 0.0001) {
        vec2 offset = uv.yx * curvature;
        uv += uv * (offset * offset);
    }
    uv = uv * 0.5 + 0.5;

    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        finalColor = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }

    float pixelOffset = aberration / max(resolution.x, 1.0);
    float red = texture(texture0, vec2(clamp(uv.x + pixelOffset, 0.0, 1.0), uv.y)).r;
    vec4 centreSample = texture(texture0, uv);
    float blue = texture(texture0, vec2(clamp(uv.x - pixelOffset, 0.0, 1.0), uv.y)).b;

    vec3 colour = vec3(red, centreSample.g, blue);

    float scanline = sin(uv.y * resolution.y * 3.14159265) * 0.5 + 0.5;
    colour *= mix(1.0, 0.60 + 0.40 * scanline, clamp(scanlineIntensity, 0.0, 1.0));

    vec2 vig = uv * (1.0 - uv.yx);
    float vigFactor = clamp(pow(max(vig.x * vig.y * 16.0, 0.0), 0.25), 0.0, 1.0);
    colour *= mix(1.0, vigFactor, clamp(vignetteIntensity, 0.0, 1.0));

    finalColor = vec4(colour, centreSample.a) * colDiffuse * fragColor;
}
