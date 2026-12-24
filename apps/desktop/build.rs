//! Embeds the app icon in the Windows executable, so Explorer and
//! shortcuts show it. Adapted from frangcisneros/graft@9d03376
//! (that commit as a whole does not compile — it also includes a
//! graft-icon.png that was never committed — but this build.rs is
//! sound). Two deliberate deviations from the original:
//!   - windres is searched for on PATH *and* in the standard Git /
//!     MSYS2 install locations (GitHub's windows runners ship Git
//!     for Windows but may not put its mingw64/bin on PATH).
//!   - a missing or failing windres is a cargo:warning, never a
//!     panic: the icon is cosmetic and must not break the build.

use std::{
    env,
    path::{Path, PathBuf},
    process::Command,
};

fn main() {
    println!("cargo:rerun-if-changed=assets/graft.rc");
    println!("cargo:rerun-if-changed=assets/graft.ico");
    if env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }
    let manifest_dir = PathBuf::from(env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR"));
    let assets = manifest_dir.join("assets");
    let out_dir = PathBuf::from(env::var("OUT_DIR").expect("OUT_DIR"));
    let object = out_dir.join("graft.res.o");

    let Some(windres) = find_windres() else {
        println!("cargo:warning=windres not found; graft.exe ships without an embedded icon");
        return;
    };
    let status = Command::new(&windres)
        .arg("-I")
        .arg(&assets)
        .arg("-i")
        .arg(assets.join("graft.rc"))
        .arg("-O")
        .arg("coff")
        .arg("-o")
        .arg(&object)
        .status();
    match status {
        Ok(s) if s.success() => {
            println!("cargo:rustc-link-arg-bins={}", object.display());
        }
        other => {
            println!("cargo:warning=windres failed ({other:?}); shipping without embedded icon");
        }
    }
}

fn find_windres() -> Option<PathBuf> {
    // PATH first (frangcisneros' original search).
    if let Some(path) = env::var_os("PATH") {
        for dir in env::split_paths(&path) {
            let candidate = dir.join("windres.exe");
            if candidate.is_file() {
                return Some(candidate);
            }
        }
    }
    // Standard locations the PATH search misses.
    let mut candidates: Vec<PathBuf> = vec![PathBuf::from(r"C:\msys64\mingw64\bin\windres.exe")];
    for var in ["ProgramFiles", "ProgramFiles(x86)", "LOCALAPPDATA"] {
        if let Some(base) = env::var_os(var) {
            for tail in [
                r"Git\mingw64\bin\windres.exe",
                r"Programs\Git\mingw64\bin\windres.exe",
            ] {
                candidates.push(Path::new(&base).join(tail));
            }
        }
    }
    candidates.into_iter().find(|c| c.is_file())
}
