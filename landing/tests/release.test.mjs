import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync, readdirSync, statSync} from "node:fs";

const read = path => readFileSync(new URL("../" + path, import.meta.url), "utf8");
const {repository, tag, asset} = JSON.parse(read("../packaging/release.json"));
const download = repository + "/releases/download/" + tag + "/" + asset;
const release = repository + "/releases/tag/" + tag;
const dir = "dist/client/";
const html = read(dir + "index.html");
const app = read(dir + html.match(/<script [^>]*src="\/([^"]+\.js)"/)[1]);
const css = read(dir + html.match(/<link [^>]*href="\/([^"]+\.css)"/)[1]);

test("DMG, tag, app version, web links and verification instructions agree", () => {
  const plist = read("../packaging/Info.plist");
  const version = plist.match(/<key>CFBundleShortVersionString<\/key>\s*<string>([^<]+)/)[1];
  assert.match(tag, /^v\d+\.\d+\.\d+(-beta\.\d+)?$/);
  assert.equal(tag.split("-")[0], "v" + version);
  assert.equal(asset, "Lira-" + tag.slice(1) + "-arm64.dmg");
  assert.ok(html.includes(download));
  assert.ok(app.includes(download) && app.includes(release));
  assert.ok(app.includes("Developer ID"));
  assert.ok(read("../README.md").includes(download));
  assert.ok(read("../SECURITY.md").includes(download + ".sha256"));
});

test("Public site uses one cover and no review links", () => {
  assert.ok(html.includes('rel="canonical" href="https://lira-voice.vercel.app/"'));
  assert.ok(!/noindex|nofollow|preview\.vercel\.app|Обложки|\?v=|прежний дизайн|Предпросмотр/i.test(html + app));
  assert.ok(!/\.folder|\.pocket|\.meadow/.test(css));
  assert.ok(read(dir + "robots.txt").includes("Allow: /"));
  const headers = JSON.parse(read("vercel.json")).headers.flatMap(rule=>rule.headers);
  assert.ok(!headers.some(h=>/noindex/i.test(h.value)));
  assert.match(headers.find(h=>h.key==="Permissions-Policy").value,/microphone=\(\)/);
});

test("Production media includes all app screens, posters and local assets", () => {
  const media = new URL("../" + dir + "media/", import.meta.url);
  const files = readdirSync(media);
  for (const id of ["home","pill","access","models"]) {
    for (const theme of ["light","dark"]) assert.ok(files.includes("panel-"+id+"-"+theme+".webp"));
  }
  for (const [file] of (html + app + css).matchAll(/\/(?:media|assets)\/[\w.-]+\.(?:webp|svg|mp4|woff2|js|css)/g)) {
    assert.ok(statSync(new URL("../" + dir + file.slice(1), import.meta.url)).size>0,file);
  }
  for (const file of ["blue.webp","meadow.webp","pocket.webp"]) assert.ok(!files.includes(file));
});

test("Both cuts of the film are silent and use the same timeline", () => {
  const timeline = JSON.parse(read("film/timeline.json"));
  for (const name of ["lira-small.mp4","lira-mac.mp4"]) {
    const file = readFileSync(new URL("../" + dir + "media/" + name, import.meta.url));
    assert.ok(file.includes("avc1") && file.includes("vide"));
    assert.ok(!file.includes("soun"));
    const offset = file.indexOf("mvhd");
    assert.ok(offset>0 && offset < file.indexOf("mdat"));
    assert.equal(file.readUInt8(offset+4),0);
    const seconds = file.readUInt32BE(offset+20)/file.readUInt32BE(offset+16);
    assert.equal(seconds,timeline.length);
  }
});
