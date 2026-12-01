import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { createGhosttyHostHarness } from "./ghostty_runtime_adapter.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT_DIR = path.resolve(__dirname, "..");
const DEFAULT_WASM_PATH = path.join(ROOT_DIR, ".runtime", "ghostty-vt.wasm");

function parseJson(text) {
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
}

function parseMoonTestResultRows(output) {
  const rows = [];
  const pattern =
    /----- BEGIN MOON TEST RESULT -----\n([\s\S]*?)\n----- END MOON TEST RESULT -----/g;

  while (true) {
    const match = pattern.exec(output);
    if (!match) break;
    const payload = parseJson(match[1].trim());
    const filename = payload?.file ?? payload?.filename;
    if (
      !payload ||
      payload.type === "start" ||
      typeof filename !== "string" ||
      typeof payload.message !== "string"
    ) {
      continue;
    }
    const rawIndex = payload.index;
    const index = typeof rawIndex === "number"
      ? rawIndex
      : typeof rawIndex === "string"
      ? Number.parseInt(rawIndex, 10)
      : Number.NaN;
    if (!Number.isFinite(index)) continue;
    rows.push({
      filename,
      index,
      testName: payload.test_name ?? "",
      message: payload.message,
    });
  }

  return rows;
}

function normalizeRuntimeFailure(runtimeError) {
  if (runtimeError === undefined) return undefined;
  return runtimeError.length > 0 ? runtimeError : "runtime error";
}

function makeResultKey(filename, index) {
  return `${filename}:${index}`;
}

function flattenCompatTests(rawInfo) {
  const out = [];
  for (const [filename, tests] of Object.entries(rawInfo.no_args_tests ?? {})) {
    for (const test of tests) {
      out.push({
        filename,
        index: test.index,
        name: test.name,
      });
    }
  }
  return out;
}

function buildWasmImports(chars, importDefs, harness, getMemory) {
  const modules = {
    ghostty_bridge: harness.ghostty_bridge,
    ghostty_host: harness.ghostty_host,
    __moonbit_fs_unstable: harness.__moonbit_fs_unstable,
  };
  const ensureModule = (moduleName) => {
    if (!modules[moduleName]) {
      modules[moduleName] = {};
    }
    return modules[moduleName];
  };

  for (const importDef of importDefs) {
    const { module, name, kind } = importDef;
    if (kind === "function" && module === "wasi_snapshot_preview1" && name === "fd_write") {
      ensureModule(module).fd_write = (fd, iovecs, count, written) => {
        if (fd !== 1 && fd !== 2) return 8;
        const buffer = getMemory().buffer;
        const bytes = new Uint8Array(buffer);
        const view = new DataView(buffer);
        let total = 0;
        for (let i = 0; i < count; i++) {
          const address = view.getUint32(iovecs + i * 8, true);
          const length = view.getUint32(iovecs + i * 8 + 4, true);
          for (const byte of bytes.subarray(address, address + length)) chars.push(byte);
          total += length;
        }
        view.setUint32(written, total, true);
        return 0;
      };
      continue;
    }
    if (kind === "function" && module === "spectest" && name === "print_char") {
      ensureModule("spectest").print_char = (c) => {
        chars.push(c & 0xff);
      };
      continue;
    }
    if (kind === "tag" && module === "exception" && name === "tag") {
      if (typeof WebAssembly.Tag !== "function") {
        throw new Error("WebAssembly.Tag is not available in this runtime");
      }
      ensureModule("exception").tag = new WebAssembly.Tag({
        parameters: [],
        results: [],
      });
      continue;
    }
    if (kind === "function" && module === "exception" && name === "throw") {
      ensureModule("exception").throw = (...payload) => {
        if (typeof WebAssembly.Exception !== "function") {
          throw new Error("WebAssembly.Exception is not available in this runtime");
        }
        const tag = ensureModule("exception").tag;
        if (!tag) {
          throw new Error("exception.tag is not initialized");
        }
        throw new WebAssembly.Exception(tag, payload);
      };
      continue;
    }
    if (!modules[module] || typeof modules[module][name] !== "function") {
      throw new Error(`unsupported wasm import: ${module}.${name}:${kind}`);
    }
  }

  return modules;
}

async function runGeneratedWasm(wasmPath, tests, harness) {
  const chars = [];
  try {
    const wasmBytes = new Uint8Array(await fs.readFile(wasmPath));
    const module = await WebAssembly.compile(wasmBytes);
    let memory;
    const imports = buildWasmImports(chars, WebAssembly.Module.imports(module), harness, () => memory);
    const { exports } = await WebAssembly.instantiate(module, imports);
    memory = exports.memory;
    const start = exports._start;
    if (typeof start === "function") {
      start();
    }
    const execute = exports.moonbit_test_driver_internal_execute;
    const finish = exports.moonbit_test_driver_finish;
    if (typeof execute !== "function") {
      throw new Error("moonbit_test_driver_internal_execute is not exported");
    }
    for (const test of tests) {
      execute(test.filename, test.index);
    }
    if (typeof finish === "function") {
      finish();
    }
    return {
      output: new TextDecoder().decode(Uint8Array.from(chars)),
    };
  } catch (error) {
    return {
      output: new TextDecoder().decode(Uint8Array.from(chars)),
      runtimeError: error instanceof Error ? error.stack || error.message : String(error),
    };
  }
}

async function runTarget(target) {
  const testDir = path.join(ROOT_DIR, "_build", target, "debug", "test");
  const infoPath = path.join(testDir, "__whitebox_test_info.json");
  const wasmPath = path.join(testDir, "libghostty.whitebox_test.wasm");
  const rawInfo = parseJson(await fs.readFile(infoPath, "utf8"));
  if (!rawInfo) {
    throw new Error(`failed to parse ${infoPath}`);
  }
  const tests = flattenCompatTests(rawInfo);
  const harness = await createGhosttyHostHarness({
    wasmPath: process.env.LIBGHOSTTY_WASM_PATH || DEFAULT_WASM_PATH,
  });
  const runResult = await runGeneratedWasm(wasmPath, tests, harness);
  const rows = parseMoonTestResultRows(runResult.output);
  const runtimeFailure = normalizeRuntimeFailure(runResult.runtimeError);
  const byKey = new Map(rows.map((row) => [makeResultKey(row.filename, row.index), row]));

  const results = tests.map((test) => {
    const row = byKey.get(makeResultKey(test.filename, test.index));
    if (!row) {
      return {
        name: test.name,
        passed: false,
        error: runtimeFailure ?? "No result",
      };
    }
    if (row.message.length === 0) {
      return {
        name: row.testName || test.name,
        passed: true,
      };
    }
    return {
      name: row.testName || test.name,
      passed: false,
      error: row.message,
    };
  });

  return {
    target,
    output: runResult.output,
    runtimeError: runtimeFailure,
    results,
    success: runtimeFailure === undefined && results.every((result) => result.passed),
  };
}

async function main() {
  const targets = process.argv.slice(2);
  const selectedTargets = targets.length > 0 ? targets : ["wasm", "wasm-gc"];
  let allPassed = true;

  for (const target of selectedTargets) {
    const result = await runTarget(target);
    for (const test of result.results) {
      if (test.passed) {
        console.log(`[${target}] PASS ${test.name}`);
      } else {
        allPassed = false;
        console.error(`[${target}] FAIL ${test.name}`);
        console.error(test.error ?? "test failed");
      }
    }
    if (result.runtimeError) {
      allPassed = false;
      console.error(`[${target}] runtime error`);
      console.error(result.runtimeError);
    }
  }

  if (!allPassed) {
    process.exitCode = 1;
    return;
  }

  console.log("wasm/wasm-gc parity checks passed");
}

await main();
