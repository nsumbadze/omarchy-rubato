import assert from "node:assert/strict"
import test from "node:test"
import {readFileSync, existsSync, readdirSync, lstatSync} from "node:fs"

const manifest = JSON.parse(readFileSync("manifest.json"))
test("marketplace package shape", () => {
  assert.equal(manifest.schemaVersion, 1)
  assert.equal(manifest.id, "io.github.nsumbadze.rubato")
  assert.deepEqual(manifest.kinds.sort(), ["bar-widget", "service"])
  for (const key of ["name","description","author","version","license"]) assert.ok(manifest[key].trim())
  for (const key of ["barWidget","service"]) {
    const file = manifest.entryPoints[key]
    assert.match(file, /^[A-Za-z]+\.qml$/)
    assert.ok(existsSync(file))
  }
  for (const file of ["preview.png","README.md","LICENSE"]) assert.ok(existsSync(file))
})
function runtime(dir) {
  const files = []
  for (const name of readdirSync(dir)) {
    if (name.startsWith(".") || name === "tests") continue
    const path = dir + "/" + name
    const info = lstatSync(path)
    assert.ok(!info.isSymbolicLink(), path)
    if (info.isDirectory()) files.push(...runtime(path))
    else if (/\.(js|qml)$/.test(path)) files.push(path)
  }
  return files
}
// Return the direct body of every Text item, without comments, strings or
// nested items, so that a property of a child never counts for its parent.
function textItems(source) {
  const code = source.replace(/\/\/.*|\/\*[\s\S]*?\*\/|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`/g,
    match => match.startsWith("/") ? " " : '""')
  return Array.from(code.matchAll(/\bText\s*\{/g), match => {
    let body = ""
    let depth = 1
    for (let i = match.index + match[0].length; i < code.length && depth; i++) {
      if (code[i] === "{") depth++
      else if (code[i] === "}") depth--
      else if (depth === 1) body += code[i]
    }
    return body
  })
}
const plain = body => /\btextFormat:\s*Text\.PlainText\b/.test(body)
test("the plain text guard checks each item", () => {
  const good = 'Text { text: "}"; textFormat: Text.PlainText }'
  const check = source => textItems(source).map(plain).join()
  assert.equal(check(good), "true")
  assert.equal(check(`Item { ${good} Text { text: "a" } }`), "true,false")
  assert.equal(check(`Text { ${good} }`), "false,true")
  assert.equal(check("Text { Item { x: 1 } textFormat: Text.PlainText }"), "true")
  assert.equal(check("Text { // textFormat: Text.PlainText\n }"), "false")
  assert.equal(check("Text { textFormat: Text.RichText }"), "false")
})
test("no external launch, direct artwork image binding or automatic text sinks", () => {
  const catalog = JSON.parse(readFileSync("i18n/en.json"))
  for (const file of runtime(".")) {
    const source = readFileSync(file,"utf8")
    assert.doesNotMatch(source, /execDetached|\.run\(|XMLHttpRequest|Qt\.openUrlExternally|Text\.AutoText|source:\s*.*trackArtUrl/)
    for (const body of textItems(source)) assert.ok(plain(body), file + ": Text without Text.PlainText")
    for (const [,key] of source.matchAll(/\.t\("([a-zA-Z]+)"\)/g)) assert.ok(catalog[key], key)
  }
})
