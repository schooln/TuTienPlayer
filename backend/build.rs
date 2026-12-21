fn main() {
    if std::env::var_os("CARGO_FEATURE_DESKTOP").is_none() {
        return;
    }
    println!("cargo:rerun-if-changed=desktop.c");
    let mut build = cc::Build::new();
    build.file("desktop.c");
    if std::env::var("CARGO_CFG_TARGET_OS").unwrap() == "windows" {
        build.compile("launcher");
        for lib in ["user32", "gdi32"] {
            println!("cargo:rustc-link-lib={lib}");
        }
    } else {
        let pkg = std::process::Command::new("pkg-config")
            .args(["--cflags", "--libs", "gtk+-3.0"])
            .output()
            .unwrap();
        assert!(pkg.status.success(), "Install GTK3 development headers");
        for arg in String::from_utf8(pkg.stdout).unwrap().split_whitespace() {
            if let Some(lib) = arg.strip_prefix("-l") {
                println!("cargo:rustc-link-lib={lib}");
            } else {
                build.flag(arg);
            }
        }
        build.compile("launcher");
    }
}
