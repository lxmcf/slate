#version 330 core

#shader vertex
in vec3 vertexPosition;
in vec2 vertexTexCoord;
in vec3 vertexNormal;
in vec4 vertexColour;

uniform mat4 mvp;
uniform mat4 matModel;
uniform mat4 matNormal;

out vec3 fragPosition;
out vec2 fragTexCoord;
out vec4 fragColour;
out vec3 fragNormal;

void main() {
    fragPosition = vec3(matModel * vec4(vertexPosition, 1.0));
    fragTexCoord = vertexTexCoord;
    fragColour = vertexColour;

    vec3 transformedNormal = mat3(matNormal) * vertexNormal;
    fragNormal = length(transformedNormal) > 0.0001 ? normalize(transformedNormal) : vec3(0.0, 1.0, 0.0);

    gl_Position = mvp * vec4(vertexPosition, 1.0);
}

#shader fragment
in vec3 fragPosition;
in vec2 fragTexCoord;
in vec4 fragColour;
in vec3 fragNormal;

uniform sampler2D texture0;
uniform vec4 colDiffuse;

uniform vec4 ambient;
uniform vec3 sunDir;
uniform vec4 sunColour;
uniform vec3 viewPos;
uniform float specularStrength = 0.3;

// --- Fog Uniforms ---
uniform vec4 fogColour;
uniform float fogStart;
uniform float fogEnd;
uniform float fogDensity;
uniform int fogMode; // 0 = Disabled, 1 = Linear, 2 = Exponential

out vec4 finalColour;

void main() {
    vec4 texelColour = texture(texture0, fragTexCoord);
    vec4 baseColour = texelColour * colDiffuse * fragColour;

    if (baseColour.a <= 0.01) {
        discard;
    }

    vec3 normal = length(fragNormal) > 0.0001 ? normalize(fragNormal) : vec3(0.0, 1.0, 0.0);
    vec3 lightDir = normalize(-sunDir);

    float NdotL = max(dot(normal, lightDir), 0.0);
    vec3 diffuse = sunColour.rgb * NdotL;

    vec3 specular = vec3(0.0);
    if (specularStrength > 0.0 && NdotL > 0.0) {
        vec3 viewDir = normalize(viewPos - fragPosition);
        vec3 halfDir = normalize(lightDir + viewDir);
        float specAngle = max(dot(normal, halfDir), 0.0);
        float spec = pow(specAngle, 32.0);
        specular = sunColour.rgb * spec * specularStrength;
    }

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

    finalColour = vec4(litColour, baseColour.a);
}
