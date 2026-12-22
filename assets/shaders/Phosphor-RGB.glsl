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
    vec4 color = texture2D(Texture, vTexCoord);
    float subpixel = mod(floor(vTexCoord.x * OutputSize.x * 3.0), 3.0);
    vec3 mask = vec3(0.96);
    if (subpixel < 1.0) mask.r = 1.0;
    else if (subpixel < 2.0) mask.g = 1.0;
    else mask.b = 1.0;
    float scanline = mod(floor(vTexCoord.y * OutputSize.y), 2.0);
    color.rgb *= mask * mix(0.94, 1.0, scanline);
    FragColor = color;
}
#endif
