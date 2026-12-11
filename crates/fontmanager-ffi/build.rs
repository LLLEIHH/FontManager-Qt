use std::fs;
use std::path::PathBuf;

fn main() {
    cxx_build::bridge("src/lib.rs")
        .std("c++17")
        .compile("fontmanager_ffi_cxx");

    // Always materialize real header copies under `<target>/cxxbridge/` so CMake
    // finds them regardless of Windows symlink privileges or Cargo build-dir layout.
    if let (Ok(out_dir), Ok(manifest_dir)) = (
        std::env::var("OUT_DIR"),
        std::env::var("CARGO_MANIFEST_DIR"),
    ) {
        let src_inc = PathBuf::from(&out_dir).join("cxxbridge").join("include");
        let target_dir = std::env::var("CARGO_TARGET_DIR")
            .map(PathBuf::from)
            .unwrap_or_else(|_| PathBuf::from(&manifest_dir).join("..").join("..").join("target"));
        let dst_root = target_dir.join("cxxbridge");
        for rel in ["fontmanager-ffi/src/lib.rs.h", "rust/cxx.h"] {
            let src = src_inc.join(rel);
            let dst = dst_root.join(rel);
            if src.is_file() {
                if let Some(parent) = dst.parent() {
                    let _ = fs::create_dir_all(parent);
                }
                let _ = fs::copy(&src, &dst);
            }
        }
    }

    println!("cargo:rerun-if-changed=src/lib.rs");
}
