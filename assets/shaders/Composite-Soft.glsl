#ifdef VERTEX
in vec2 VertexCoord;
in vec2 TexCoord;
out vec2 vTexCoord;

void main() {
    gl_Position = vec4(VertexCoord * 2.0 - 1.0, 0.0, 1.0);
    vTexCoord = TexCoord;
}
#endif

#ifdef FRAGMENT
uniform sampler2D Texture;
uniform vec2 InputSize;
uniform vec2 OutputSize;
in vec2 vTexCoord;
out vec4 FragColor;

void main() {
    vec2 texel = 0.35 / InputSize;
    vec4 center = texture2D(Texture, vTexCoord);
    vec4 left = texture2D(Texture, vTexCoord - vec2(texel.x, 0.0));
    vec4 right = texture2D(Texture, vTexCoord + vec2(texel.x, 0.0));
    vec3 softened = center.rgb * 0.72 + (left.rgb + right.rgb) * 0.14;
    float scanline = mod(floor(vTexCoord.y * OutputSize.y), 2.0);
    FragColor = vec4(softened * mix(0.96, 1.0, scanline), center.a);
}
#endif
