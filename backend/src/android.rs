#![cfg(target_os = "android")]
#[path = "main.rs"]
#[allow(dead_code)]
mod api;

use std::sync::Mutex;
use tokio::runtime::Runtime;

static SERVER: Mutex<Option<Runtime>> = Mutex::new(None);

#[unsafe(no_mangle)]
pub extern "system" fn Java_vn_schooln_server_Host_startNative(_: usize, _: usize, ip: i32) -> i32 {
    let Ok(mut server) = SERVER.lock() else {
        return -1;
    };
    if server.is_some() {
        return -1;
    }
    let Ok(rt) = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .enable_all()
        .build()
    else {
        return -1;
    };
    let addr = std::net::Ipv4Addr::from(ip as u32);
    let Ok(listener) = rt.block_on(tokio::net::TcpListener::bind((addr, 8787))) else {
        return -2;
    };
    rt.spawn(async move {
        let _ = axum::serve(listener, api::router()).await;
    });
    *server = Some(rt);
    0
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_vn_schooln_server_Host_stopNative(_: usize, _: usize) {
    if let Ok(mut server) = SERVER.lock() {
        if let Some(rt) = server.take() {
            rt.shutdown_background();
        }
    }
}
