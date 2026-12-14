#version 100

// GLSL ES 1.00 (WebGL1) variant of billboard_unlit.glsl. Keep the two in step.

#shader vertex
attribute vec3 vertexPosition;
attribute vec2 vertexTexCoord;
attribute vec4 vertexColour;

uniform mat4 mvp;

varying vec2 fragTexCoord;
varying vec4 fragColour;
varying vec3 fragPosition;

void main() {
    fragTexCoord = vertexTexCoord;
    fragColour = vertexColour;
    fragPosition = vertexPosition;

    gl_Position = mvp * vec4(vertexPosition, 1.0);
}

#shader fragment
precision mediump float;

varying vec2 fragTexCoord;
varying vec4 fragColour;
varying vec3 fragPosition;

uniform sampler2D texture0;
uniform vec4 colDiffuse;

uniform vec3 viewPos;
uniform vec4 fogColour;
uniform float fogStart;
uniform float fogEnd;
uniform float fogDensity;
uniform int fogMode; // 0 = Disabled, 1 = Linear, 2 = Exponential

void main() {
    vec4 texelColour = texture2D(texture0, fragTexCoord);
    vec4 baseColour = texelColour * colDiffuse * fragColour;

    if (baseColour.a <= 0.01) {
        discard;
    }

    vec3 litColour = baseColour.rgb;

    if (fogMode > 0) {
        float distanceToCamera = length(viewPos - fragPosition);
        float fogFactor = 0.0;

        if (fogMode == 1) {
            fogFactor = clamp((distanceToCamera - fogStart) / max(0.001, fogEnd - fogStart), 0.0, 1.0);
        } else if (fogMode == 2) {
            float fogExponent = distanceToCamera * fogDensity;
            fogFactor = 1.0 - clamp(exp(-fogExponent * fogExponent), 0.0, 1.0);
        }

        litColour = mix(litColour, fogColour.rgb, fogFactor);
    }

    gl_FragColor = vec4(litColour, baseColour.a);
}
