// The Asciify thermal field is smooth. Render its three lighting values into
// a small texture, then draw palette colors, grain and glyphs at native size.
const passes = new WeakMap();
const fieldScale = 4;

function compile(gl, type, source) {
  const shader = gl.createShader(type);
  if (!shader) return null;
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (gl.getShaderParameter(shader, gl.COMPILE_STATUS)) return shader;
  gl.deleteShader(shader);
  return null;
}

function createPass(gl, vertexSource, fieldSource, outputProgram) {
  if (!gl.getExtension('EXT_color_buffer_float')) return null;
  const vertex = compile(gl, gl.VERTEX_SHADER, vertexSource);
  const fragment = compile(gl, gl.FRAGMENT_SHADER, fieldSource);
  const program = vertex && fragment && gl.createProgram();
  if (program) {
    gl.attachShader(program, vertex);
    gl.attachShader(program, fragment);
    gl.linkProgram(program);
  }
  if (vertex) gl.deleteShader(vertex);
  if (fragment) gl.deleteShader(fragment);
  if (!program) return null;
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
    gl.deleteProgram(program);
    return null;
  }

  const framebuffer = gl.createFramebuffer();
  const texture = gl.createTexture();
  if (!framebuffer || !texture) {
    if (framebuffer) gl.deleteFramebuffer(framebuffer);
    if (texture) gl.deleteTexture(texture);
    gl.deleteProgram(program);
    return null;
  }
  gl.activeTexture(gl.TEXTURE1);
  gl.bindTexture(gl.TEXTURE_2D, texture);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.activeTexture(gl.TEXTURE0);

  const locations = Object.fromEntries(
    ['uRes', 'uTime', 'uStyle', 'uBass', 'uMid', 'uTreble', 'uPointer', 'uPointerOn', 'uPulse']
      .map(name => [name, gl.getUniformLocation(program, name)]),
  );
  return {
    program, framebuffer, texture, locations, width: 0, height: 0,
    sampler: gl.getUniformLocation(outputProgram, 'uAsciifyField'),
    enabled: gl.getUniformLocation(outputProgram, 'uAsciifyFieldReady'),
  };
}

export function releaseThermalField(gl) {
  const pass = passes.get(gl);
  if (pass) {
    gl.deleteTexture(pass.texture);
    gl.deleteFramebuffer(pass.framebuffer);
    gl.deleteProgram(pass.program);
  }
  passes.delete(gl);
}

export function drawThermalFrame(gl, outputProgram, canvas, vertexSource, fieldSource, values) {
  let pass = passes.get(gl);
  if (values.style < 3 || values.scale < 1.5) {
    if (pass) gl.uniform1i(pass.enabled, 0);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    return;
  }

  if (pass === undefined) {
    pass = createPass(gl, vertexSource, fieldSource, outputProgram);
    passes.set(gl, pass);
  }
  if (!pass) {
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    return;
  }

  const width = Math.max(1, Math.ceil(canvas.width / fieldScale));
  const height = Math.max(1, Math.ceil(canvas.height / fieldScale));
  gl.activeTexture(gl.TEXTURE1);
  gl.bindTexture(gl.TEXTURE_2D, pass.texture);
  gl.bindFramebuffer(gl.FRAMEBUFFER, pass.framebuffer);
  if (width !== pass.width || height !== pass.height) {
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, width, height, 0, gl.RGBA, gl.HALF_FLOAT, null);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, pass.texture, 0);
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.activeTexture(gl.TEXTURE0);
      gl.uniform1i(pass.enabled, 0);
      releaseThermalField(gl);
      passes.set(gl, null);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
      return;
    }
    pass.width = width;
    pass.height = height;
  }

  gl.viewport(0, 0, width, height);
  gl.useProgram(pass.program);
  const loc = pass.locations;
  gl.uniform2f(loc.uRes, canvas.width, canvas.height);
  gl.uniform1f(loc.uTime, values.time);
  gl.uniform1i(loc.uStyle, values.style);
  gl.uniform1f(loc.uBass, values.bass);
  gl.uniform1f(loc.uMid, values.mid);
  gl.uniform1f(loc.uTreble, values.treble);
  gl.uniform2f(loc.uPointer, values.pointerX, values.pointerY);
  gl.uniform1f(loc.uPointerOn, values.pointerOn);
  gl.uniform3f(loc.uPulse, values.pulseX, values.pulseY, values.pulseAge);
  gl.drawArrays(gl.TRIANGLES, 0, 3);

  gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  gl.viewport(0, 0, canvas.width, canvas.height);
  gl.useProgram(outputProgram);
  gl.uniform1i(pass.sampler, 1);
  gl.uniform1i(pass.enabled, 1);
  gl.activeTexture(gl.TEXTURE0);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
}
