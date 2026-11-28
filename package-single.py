#!/usr/bin/env python3
"""Package the Godot web export as one self-contained HTML file.

Embeds index.wasm + index.pck as base64, intercepts window.fetch so the
engine loads them from memory, and serves the two audio worklets as blob
URLs (addModule does not go through fetch). The result runs on plain static
hosting with no COOP/COEP headers (threads-off build).
"""
import base64
import pathlib

SRC = pathlib.Path('/home/hatch/workspace/dungeon-prototype/web-export')
OUT = pathlib.Path('/home/hatch/workspace/dungeon-prototype/web-export-single')
OUT.mkdir(parents=True, exist_ok=True)


def b64(path: pathlib.Path) -> str:
    return base64.b64encode(path.read_bytes()).decode('ascii')


def js_chunks(s: str, n: int = 4 * 1024 * 1024) -> str:
    """Split a long base64 string into JS string literals joined with +."""
    parts = [s[i:i + n] for i in range(0, len(s), n)]
    return ' +\n'.join('"%s"' % p for p in parts)


# --- patch index.js: worklet paths become runtime blob URLs ---
js = (SRC / 'index.js').read_text()
assert js.count('GodotConfig.locate_file("godot.audio.worklet.js")') == 1
assert js.count('GodotConfig.locate_file("godot.audio.position.worklet.js")') == 1
js = js.replace('GodotConfig.locate_file("godot.audio.worklet.js")', 'window.__workletMain')
js = js.replace('GodotConfig.locate_file("godot.audio.position.worklet.js")', 'window.__workletPos')
assert '</script' not in js.lower(), 'index.js contains a closing script tag'

# --- build the bootstrap script ---
wasm_b64 = b64(SRC / 'index.wasm')
pck_b64 = b64(SRC / 'index.pck')
wk_main_b64 = b64(SRC / 'index.audio.worklet.js')
wk_pos_b64 = b64(SRC / 'index.audio.position.worklet.js')

bootstrap_lines = []
bootstrap_lines.append('<script>')
bootstrap_lines.append('(function () {')
bootstrap_lines.append('  function b64ToBytes(b64) {')
bootstrap_lines.append('    var bin = atob(b64);')
bootstrap_lines.append('    var bytes = new Uint8Array(bin.length);')
bootstrap_lines.append('    for (var i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);')
bootstrap_lines.append('    return bytes;')
bootstrap_lines.append('  }')
bootstrap_lines.append('  var wasmBytes = b64ToBytes(' + js_chunks(wasm_b64) + ');')
bootstrap_lines.append('  var pckBytes = b64ToBytes(' + js_chunks(pck_b64) + ');')
bootstrap_lines.append('  window.__workletMain = URL.createObjectURL(new Blob([b64ToBytes(' + js_chunks(wk_main_b64) + ')], {type: "text/javascript"}));')
bootstrap_lines.append('  window.__workletPos = URL.createObjectURL(new Blob([b64ToBytes(' + js_chunks(wk_pos_b64) + ')], {type: "text/javascript"}));')
bootstrap_lines.append('  var __origFetch = window.fetch.bind(window);')
bootstrap_lines.append('  window.fetch = function (url, opts) {')
bootstrap_lines.append('    var u = String(url);')
bootstrap_lines.append("    if (u === 'index.wasm' || u.endsWith('/index.wasm')) {")
bootstrap_lines.append("      return Promise.resolve(new Response(wasmBytes, {headers: {'Content-Type': 'application/wasm'}}));")
bootstrap_lines.append('    }')
bootstrap_lines.append("    if (u === 'index.pck' || u.endsWith('/index.pck')) {")
bootstrap_lines.append("      return Promise.resolve(new Response(pckBytes, {headers: {'Content-Type': 'application/octet-stream'}}));")
bootstrap_lines.append('    }')
bootstrap_lines.append('    return __origFetch(url, opts);')
bootstrap_lines.append('  };')
bootstrap_lines.append('})();')
bootstrap_lines.append('</script>')
bootstrap = '\n'.join(bootstrap_lines)

# --- assemble the single HTML file ---
html = (SRC / 'index.html').read_text()
png_b64 = b64(SRC / 'index.png')
html = html.replace('src="index.png"', 'src="data:image/png;base64,' + png_b64 + '"')
html = html.replace('<script src="index.js"></script>', '<script>\n' + js + '\n</script>')
assert '<script>\nconst GODOT_CONFIG' in html
html = html.replace('<script>\nconst GODOT_CONFIG', bootstrap + '\n<script>\nconst GODOT_CONFIG', 1)

out = OUT / 'emberdeep-delve.html'
out.write_text(html)
print('wrote', out, out.stat().st_size, 'bytes')
