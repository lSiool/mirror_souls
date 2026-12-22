// Модель поверх ролика и отдельно: сетка со скиннингом, кости всех кадров лежат в одной текстуре.
const VS = `#version 300 es
layout(location=0) in vec3 p; layout(location=1) in vec2 uv; layout(location=2) in uvec4 bi; layout(location=3) in vec4 bw;
uniform highp sampler2D bones; uniform int frame; uniform vec4 mx, my, mz; uniform vec2 size; out vec2 vuv; out vec3 pos;
vec3 at(uint b) { int c = int(b) * 3; vec4 q = vec4(p, 1.);
  return vec3(dot(texelFetch(bones, ivec2(c, frame), 0), q), dot(texelFetch(bones, ivec2(c + 1, frame), 0), q), dot(texelFetch(bones, ivec2(c + 2, frame), 0), q)); }
void main() {
  vec3 x = at(bi.x) * bw.x + at(bi.y) * bw.y + at(bi.z) * bw.z + at(bi.w) * bw.w;
  vec4 q = vec4(x, 1.); pos = vec3(dot(mx, q), -dot(my, q), dot(mz, q) * size.y); vuv = uv;
  gl_Position = vec4(2. * dot(mx, q) / size.x - 1., 1. - 2. * dot(my, q) / size.y, dot(mz, q), 1.);
}`;
const FS = `#version 300 es
precision highp float; in vec2 vuv; in vec3 pos; uniform sampler2D tex; uniform vec4 flat_colour; out vec4 o;
void main() {
  vec3 n = normalize(cross(dFdx(pos), dFdy(pos)));
  vec3 c = mix(texture(tex, vuv).rgb, flat_colour.rgb, flat_colour.a);
  o = vec4(pow(c, vec3(.8)) * (.55 + .75 * max(abs(n.z) * .7 + n.y * .3 + n.x * .15, 0.)), 1.);
}`;

export class Model {
  constructor() {
    this.canvas = document.createElement('canvas');
    const gl = this.gl = this.canvas.getContext('webgl2', { antialias: true, alpha: true });
    if (!gl) throw new Error('браузер не показывает 3D');
    const pr = this.pr = gl.createProgram();
    for (const [type, src] of [[gl.VERTEX_SHADER, VS], [gl.FRAGMENT_SHADER, FS]]) {
      const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
      gl.attachShader(pr, s);
    }
    gl.linkProgram(pr);
    if (!gl.getProgramParameter(pr, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(pr));
    gl.useProgram(pr); this.u = n => gl.getUniformLocation(pr, n);
    gl.uniform1i(this.u('bones'), 0); gl.uniform1i(this.u('tex'), 1);
    gl.enable(gl.DEPTH_TEST);
    this.bones = gl.createTexture(); this.frames = 0; this.parts = [];
  }
  setMesh(buffer, parts, url, ready) {
    const gl = this.gl;
    for (const p of this.parts) gl.deleteTexture(p.tex);
    gl.deleteBuffer(this.vbo); gl.bindBuffer(gl.ARRAY_BUFFER, this.vbo = gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, buffer, gl.STATIC_DRAW);
    for (let i = 0; i < 4; i++) gl.enableVertexAttribArray(i);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 28, 0); gl.vertexAttribPointer(1, 2, gl.FLOAT, false, 28, 12);
    gl.vertexAttribIPointer(2, 4, gl.UNSIGNED_BYTE, 28, 20); gl.vertexAttribPointer(3, 4, gl.UNSIGNED_BYTE, true, 28, 24);
    this.parts = parts.map(p => {
      const tex = gl.createTexture(), part = { ...p, tex };
      gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([150, 145, 140, 255]));
      if (p.texture) {
        const im = new Image();
        im.onload = () => {
          if (!gl.isTexture(tex)) return;
          gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, tex); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
          gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, im); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
          gl.generateMipmap(gl.TEXTURE_2D); ready();
        };
        im.src = url(p.texture);
      }
      return part;
    });
  }
  setBones(data, count) {
    const gl = this.gl;
    this.frames = data ? data.length / (count * 12) : 0;
    if (!data) return;
    gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, this.bones);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, count * 3, this.frames, 0, gl.RGBA, gl.FLOAT, data);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  }
  // rows: точка модели -> x, y на холсте (px) и глубина (-1 ближе … 1 дальше)
  draw(ctx, w, h, rows, frame, alpha) {
    const gl = this.gl, c = this.canvas;
    if (!this.frames || !this.parts.length) return;
    if (c.width < w || c.height < h) { c.width = Math.max(c.width, w); c.height = Math.max(c.height, h); }
    gl.viewport(0, c.height - h, w, h); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.uniform1i(this.u('frame'), Math.min(frame, this.frames - 1)); gl.uniform2f(this.u('size'), w, h);
    ['mx', 'my', 'mz'].forEach((n, i) => gl.uniform4fv(this.u(n), rows[i]));
    gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, this.bones); gl.activeTexture(gl.TEXTURE1);
    for (const p of this.parts) {
      gl.bindTexture(gl.TEXTURE_2D, p.tex);
      gl.uniform4f(this.u('flat_colour'), ...(p.colour || [0, 0, 0]), p.colour ? 1 : 0);
      gl.drawArrays(gl.TRIANGLES, p.start, p.count);
    }
    ctx.globalAlpha = alpha; ctx.drawImage(c, 0, 0, w, h, 0, 0, w, h); ctx.globalAlpha = 1;
  }
}
