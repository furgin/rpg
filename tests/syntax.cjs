const fs = require("node:fs");
const path = require("node:path");
const lua = require("luaparse");
for (const directory of ["RPG", "tests"]) {
  for (const name of fs.readdirSync(directory).filter(name => name.endsWith(".lua"))) {
    const file = path.join(directory, name);
    lua.parse(fs.readFileSync(file, "utf8"), { luaVersion: "5.1" });
    console.log("Lua 5.1 syntax OK: " + file);
  }
}
const toc = fs.readFileSync("RPG/RPG.toc", "utf8");
if (!toc.includes("## Interface: 16001")) throw new Error("Missing Forever interface");
for (const line of toc.split(/\r?\n/).filter(line => line && !line.startsWith("#"))) {
  if (!fs.existsSync(path.join("RPG", line))) throw new Error("Missing TOC file: " + line);
}
