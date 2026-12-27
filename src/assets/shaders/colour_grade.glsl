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

uniform float brightness = 0.0;
uniform float contrast = 1.0;
uniform float saturation = 1.0;
uniform float greyscale = 0.0;
uniform float sepia = 0.0;
uniform vec4 gradeTint = vec4(1.0, 1.0, 1.0, 1.0);

out vec4 finalColor;

void main() {
    vec4 base = texture(texture0, fragTexCoord) * colDiffuse * fragColor;
    vec3 colour = base.rgb;

    colour += brightness;
    colour = (colour - 0.5) * contrast + 0.5;

    float luminance = dot(colour, vec3(0.2126, 0.7152, 0.0722));
    colour = mix(vec3(luminance), colour, saturation);
    colour = mix(colour, vec3(luminance), clamp(greyscale, 0.0, 1.0));

    vec3 sepiaColour = vec3(
            dot(colour, vec3(0.393, 0.769, 0.189)),
            dot(colour, vec3(0.349, 0.686, 0.168)),
            dot(colour, vec3(0.272, 0.534, 0.131))
        );
    colour = mix(colour, sepiaColour, clamp(sepia, 0.0, 1.0));

    colour *= gradeTint.rgb;
    finalColor = vec4(clamp(colour, 0.0, 1.0), base.a * gradeTint.a);
}
