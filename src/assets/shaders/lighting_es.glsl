#version 100

// GLSL ES 1.00 (WebGL1) variant of lighting.glsl. Keep the two in step.

#shader vertex
attribute vec3 vertexPosition;
attribute vec2 vertexTexCoord;
attribute vec3 vertexNormal;
attribute vec4 vertexColour;

uniform mat4 mvp;
uniform mat4 matModel;
uniform mat4 matNormal;

varying vec3 fragPosition;
varying vec2 fragTexCoord;
varying vec4 fragColour;
varying vec3 fragNormal;

void main() {
    fragPosition = vec3(matModel * vec4(vertexPosition, 1.0));
    fragTexCoord = vertexTexCoord;
    fragColour = vertexColour;

    // GLSL ES 1.00 has no mat3(mat4) constructor
    fragNormal = normalize((matNormal * vec4(vertexNormal, 0.0)).xyz);

    gl_Position = mvp * vec4(vertexPosition, 1.0);
}

#shader fragment
precision mediump float;

varying vec3 fragPosition;
varying vec2 fragTexCoord;
varying vec4 fragColour;
varying vec3 fragNormal;

uniform sampler2D texture0;
uniform vec4 colDiffuse;

uniform vec4 ambient;
uniform vec3 sunDir;
uniform vec4 sunColour;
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

    vec3 normal = normalize(fragNormal);
    vec3 lightDir = normalize(-sunDir);

    float NdotL = max(dot(normal, lightDir), 0.0);
    vec3 diffuse = sunColour.rgb * NdotL;

    vec3 viewDir = normalize(viewPos - fragPosition);
    vec3 halfDir = normalize(lightDir + viewDir);
    float specAngle = max(dot(normal, halfDir), 0.0);
    float spec = pow(specAngle, 32.0) * (NdotL > 0.0 ? 1.0 : 0.0);
    vec3 specular = sunColour.rgb * spec * 0.3;

    vec3 litColour = (baseColour.rgb * (ambient.rgb + diffuse)) + specular;

    if (fogMode > 0) {
        float dist = length(viewPos - fragPosition);
        float fogFactor = 0.0;

        if (fogMode == 1) {
            fogFactor = clamp((dist - fogStart) / max(0.001, fogEnd - fogStart), 0.0, 1.0);
        } else if (fogMode == 2) {
            float fogExponent = dist * fogDensity;
            fogFactor = 1.0 - clamp(exp(-fogExponent * fogExponent), 0.0, 1.0);
        }

        litColour = mix(litColour, fogColour.rgb, fogFactor);
    }

    gl_FragColor = vec4(litColour, baseColour.a);
}
