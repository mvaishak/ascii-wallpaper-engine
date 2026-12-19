import { readFile } from 'node:fs/promises';
import { build } from 'esbuild';
import { fileURLToPath } from 'node:url';

const thermalField = fileURLToPath(new URL('../Web/thermal-field.js', import.meta.url));
const shaderChunk = /[/\\]asciify-engine[/\\]dist[/\\]kit[/\\]chunk-GBVIPTJH\.js$/;
const shaderSources = /o=a\(t\.VERTEX_SHADER,("(?:[^"\\]|\\.)*")\),l=a\(t\.FRAGMENT_SHADER,("(?:[^"\\]|\\.)*")\)/;

function replaceOnce(source, original, replacement) {
  if (source.split(original).length !== 2) {
    throw new Error('The pinned Asciify wrapped shader changed. Review the Retina optimization.');
  }
  return source.replace(original, () => replacement);
}

await build({
  entryPoints: ['Web/wallpaper.js'],
  bundle: true,
  minify: true,
  format: 'iife',
  target: 'safari17',
  outfile: process.argv[2],
  plugins: [ {
    name: 'asciify-thermal-retina',
    setup(builder) {
      builder.onLoad({ filter: shaderChunk }, async ({ path }) => {
        let source = await readFile(path, 'utf8');
        const match = source.match(shaderSources);
        if (!match) throw new Error('The pinned Asciify wrapped shaders could not be located.');
        const fragment = JSON.parse(match[2]);
        const functions = replaceOnce(fragment, 'vec3 evalWrappedField(vec2 uv) {',
          'vec3 computeWrappedField(vec2 uv) {');
        const main = functions.indexOf('void main() {');
        if (main === -1) throw new Error('The Asciify shader entry point could not be located.');
        const fieldSource = functions.slice(0, main) + `
void main() {
  outColor = vec4(computeWrappedField(vec2(vUv.x, 1.0 - vUv.y)), 1.0);
}
`;
        let output = replaceOnce(functions, 'uniform sampler2D uAtlas;', `
uniform sampler2D uAtlas;
uniform sampler2D uAsciifyField;
uniform bool uAsciifyFieldReady;`);
        output = replaceOnce(output, 'uint frame = uint(floor(timeSec * 24.0)) + 29u;', `
uint frame = uint(floor(timeSec * 24.0)) + 29u;
  if (uAsciifyFieldReady) {
    // Each half of a PCG value supplies one independent tap of the triangular grain.
    uint fineBits = pcg(px.x * 1597334677u ^ px.y * 3812015801u ^ frame * 2798796415u);
    uint toothBits = pcg(cssPx.x * 2246822519u ^ cssPx.y * 3266489917u ^ frame * 668265263u);
    float fine = float((fineBits & 65535u) + (fineBits >> 16u)) / 65535.0 - 1.0;
    float tooth = float((toothBits & 65535u) + (toothBits >> 16u)) / 65535.0 - 1.0;
    return clamp(col + vec3((fine * 0.58 + tooth * 0.42) * strength), 0.0, 1.0);
  }`);
        output = replaceOnce(output, 'void main() {', `
vec3 evalWrappedField(vec2 uv) {
  if (uAsciifyFieldReady) return texture(uAsciifyField, vec2(uv.x, 1.0 - uv.y)).rgb;
  return computeWrappedField(uv);
}
void main() {`);
        source = replaceOnce(source, match[0], `o=a(t.VERTEX_SHADER,${match[1]}),l=a(t.FRAGMENT_SHADER,${JSON.stringify(output)})`);
        source = replaceOnce(source, 'q.drawArrays(q.TRIANGLES,0,3)', `
drawThermalFrame(q,_,G,asciifyVertex,asciifyField,{
  style:h[t.style]??0,scale:a,time:b,bass:r,mid:i,treble:s,
  pointerX:T,pointerY:P,pointerOn:t.interactive?A:0,pulseX:E,pulseY:M,pulseAge:S
})`);
        source = replaceOnce(source, 'q&&(W&&q.deleteTexture', 'q&&(releaseThermalField(q),W&&q.deleteTexture');
        // Grain and Gradient both draw an opaque fullscreen triangle.
        source = replaceOnce(source, '{alpha:!0,premultipliedAlpha:!1,antialias:',
          '{alpha:m.current.finish!=="grain"&&m.current.finish!=="gradient",premultipliedAlpha:!1,antialias:');
        return {
          contents: `import { drawThermalFrame, releaseThermalField } from ${JSON.stringify(thermalField)};
const asciifyVertex = ${match[1]};
const asciifyField = ${JSON.stringify(fieldSource)};
${source}`,
          loader: 'js',
          resolveDir: path.slice(0, path.lastIndexOf('/')),
        };
      });
    },
  } ],
});
