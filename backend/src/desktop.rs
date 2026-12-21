use std::{
    ffi::{CStr, CString, c_char},
    net::{SocketAddr, TcpListener, UdpSocket},
    sync::Mutex,
};
static SERVER: Mutex<Option<std::thread::JoinHandle<()>>> = Mutex::new(None);
static STOP: Mutex<Option<tokio::sync::oneshot::Sender<()>>> = Mutex::new(None);
unsafe extern "C" {
    fn launch(ip: *const c_char);
}
pub fn run() {
    let ip = UdpSocket::bind("0.0.0.0:0")
        .and_then(|s| {
            s.connect("192.0.2.1:80")?;
            s.local_addr()
        })
        .map(|a| a.ip().to_string())
        .unwrap_or_else(|_| "127.0.0.1".into());
    let addr = CString::new(format!("{ip}:8787")).unwrap();
    // The native event loop runs synchronously while addr remains alive.
    unsafe { launch(addr.as_ptr()) };
    stop_server();
}
#[unsafe(no_mangle)]
extern "C" fn stop_server() {
    if let Some(tx) = STOP.lock().unwrap().take() {
        let _ = tx.send(());
    }
    if let Some(thread) = SERVER.lock().unwrap().take() {
        let _ = thread.join();
    }
}
#[unsafe(no_mangle)]
unsafe extern "C" fn start_server(input: *const c_char) -> i32 {
    let Ok(addr) = unsafe { CStr::from_ptr(input) }
        .to_string_lossy()
        .parse::<SocketAddr>()
    else {
        return 1;
    };
    if addr.port() == 0
        || !matches!(addr.ip(),std::net::IpAddr::V4(ip) if ip.is_private()||ip.is_loopback())
    {
        return 1;
    }
    let Ok(socket) = TcpListener::bind(addr) else {
        return 2;
    };
    if socket.set_nonblocking(true).is_err() {
        return 2;
    }
    let Ok(runtime) = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .enable_all()
        .build()
    else {
        return 2;
    };
    let (tx, rx) = tokio::sync::oneshot::channel();
    let app = super::router();
    let handle = std::thread::spawn(move || {
        runtime.block_on(async move {
            let Ok(listener) = tokio::net::TcpListener::from_std(socket) else {
                return;
            };
            tokio::select! {_=rx=>{},_=async{axum::serve(listener,app).await}=>{}}
        })
    });
    *STOP.lock().unwrap() = Some(tx);
    *SERVER.lock().unwrap() = Some(handle);
    0
}
