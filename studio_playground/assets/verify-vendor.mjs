import { createHash } from "node:crypto"
import { readdirSync, readFileSync } from "node:fs"
import { join } from "node:path"
import { fileURLToPath } from "node:url"

const vendor = fileURLToPath(new URL("./vendor/", import.meta.url))
const inventory = JSON.parse(readFileSync(join(vendor, "vendor.lock.json"), "utf8"))
const files = readdirSync(vendor, { recursive: true }).filter(name => name.endsWith(".js"))

for (const name of new Set([...files, ...Object.keys(inventory)])) {
  if (!files.includes(name)) {
    console.error(`Missing vendored file: ${name}`)
  } else if (!Object.hasOwn(inventory, name)) {
    console.error(`Missing vendor.lock.json entry: ${name}`)
  } else {
    const hash = createHash("sha256").update(readFileSync(join(vendor, name))).digest("hex")
    if (hash === inventory[name].sha256) continue
    console.error(`SHA-256 mismatch for ${name}: got ${hash}`)
  }
  process.exitCode = 1
}
