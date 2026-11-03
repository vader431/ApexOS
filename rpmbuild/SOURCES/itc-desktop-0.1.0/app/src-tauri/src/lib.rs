use tauri::{
    webview::{NewWindowResponse, WebviewBuilder},
    window::WindowBuilder,
    AppHandle, LogicalPosition, LogicalSize, Manager, WebviewUrl, WindowEvent,
};
use url::Url;

const TOOLBAR_HEIGHT: f64 = 40.0;
const HOME_URL: &str = "https://inthecrack.com/";
#[cfg(target_os = "linux")]
const DESKTOP_USER_AGENT: &str = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
#[cfg(not(target_os = "linux"))]
const DESKTOP_USER_AGENT: &str = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

const CONTENT_PANIC_INIT_SCRIPT: &str = r#"
(function () {
  window.addEventListener('keydown', function (e) {
    var isAltB = e.altKey && (e.key === 'b' || e.key === 'B');
    var isCtrlShiftSpace = e.ctrlKey && e.shiftKey && (e.code === 'Space' || e.key === ' ');
    if (isAltB || isCtrlShiftSpace) {
      e.preventDefault();
      document.querySelectorAll('video, audio').forEach(function (el) {
        try {
          el.pause();
          el.muted = true;
        } catch (_) {}
      });
      document.documentElement.style.filter = 'blur(32px) brightness(0.2)';
    }
  }, true);
})();
"#;

pub fn is_allowed_content_url(url: &Url) -> bool {
    match url.scheme() {
        "https" | "http" => {
            if let Some(host) = url.host_str() {
                let host_lower = host.to_ascii_lowercase();
                host_lower == "inthecrack.com" || host_lower.ends_with(".inthecrack.com")
            } else {
                false
            }
        }
        _ => false,
    }
}

#[tauri::command]
fn nav_back(app: AppHandle) -> Result<(), String> {
    let webview = app
        .get_webview("content")
        .ok_or_else(|| "Content webview not found".to_string())?;
    webview
        .eval("window.history.back();")
        .map_err(|e| e.to_string())
}

#[tauri::command]
fn nav_forward(app: AppHandle) -> Result<(), String> {
    let webview = app
        .get_webview("content")
        .ok_or_else(|| "Content webview not found".to_string())?;
    webview
        .eval("window.history.forward();")
        .map_err(|e| e.to_string())
}

#[tauri::command]
fn nav_reload(app: AppHandle) -> Result<(), String> {
    let webview = app
        .get_webview("content")
        .ok_or_else(|| "Content webview not found".to_string())?;
    webview
        .eval("window.location.reload();")
        .map_err(|e| e.to_string())
}

#[tauri::command]
fn nav_home(app: AppHandle) -> Result<(), String> {
    let webview = app
        .get_webview("content")
        .ok_or_else(|| "Content webview not found".to_string())?;
    let target: Url = HOME_URL
        .parse()
        .map_err(|e: url::ParseError| e.to_string())?;
    webview.navigate(target).map_err(|e| e.to_string())
}

#[tauri::command]
fn nav_to(app: AppHandle, url: String) -> Result<(), String> {
    let target: Url = url.parse().map_err(|e: url::ParseError| e.to_string())?;
    if !is_allowed_content_url(&target) {
        return Err("Navigation blocked by Domain Guard: external host not allowed".to_string());
    }
    let webview = app
        .get_webview("content")
        .ok_or_else(|| "Content webview not found".to_string())?;
    webview.navigate(target).map_err(|e| e.to_string())
}

#[tauri::command]
fn nav_search(app: AppHandle, search_text: Option<String>, category_id: u32) -> Result<(), String> {
    let webview = app
        .get_webview("content")
        .ok_or_else(|| "Content webview not found".to_string())?;
    let payload = serde_json::json!({
        "searchText": search_text,
        "categoryId": category_id,
        "page": 1
    });
    let payload_str = serde_json::to_string(&payload).map_err(|e| e.to_string())?;
    let js_encoded = serde_json::to_string(&payload_str).map_err(|e| e.to_string())?;
    let script = format!(
        "sessionStorage.setItem('search', {js_encoded}); window.location.href = 'https://inthecrack.com/search';"
    );
    webview.eval(&script).map_err(|e| e.to_string())
}

#[tauri::command]
fn set_content_privacy_mode(app: AppHandle, active: bool, muted: bool) -> Result<(), String> {
    let webview = app
        .get_webview("content")
        .ok_or_else(|| "Content webview not found".to_string())?;
    let filter_css = if active {
        "blur(32px) brightness(0.2)"
    } else {
        "none"
    };
    let pause_js = if active { "el.pause();" } else { "" };
    let script = format!(
        r#"
        (function() {{
            document.documentElement.style.transition = 'filter 0.15s ease';
            document.documentElement.style.filter = '{filter_css}';
            document.querySelectorAll('video, audio').forEach(function(el) {{
                try {{
                    {pause_js}
                    el.muted = {muted};
                }} catch (_) {{}}
            }});
        }})();
        "#
    );
    webview.eval(&script).map_err(|e| e.to_string())
}

#[tauri::command]
fn trigger_boss_key(app: AppHandle) -> Result<(), String> {
    let _ = set_content_privacy_mode(app.clone(), true, true);
    if let Some(window) = app.get_window("main") {
        let _ = window.set_title("System Dashboard");
        window.minimize().map_err(|e| e.to_string())?;
    }
    Ok(())
}

pub fn setup_main_window(app: &mut tauri::App) -> Result<(), Box<dyn std::error::Error>> {
    let width = 1280.0;
    let height = 820.0;

    let window = WindowBuilder::new(app, "main")
        .title("ITC Desktop")
        .inner_size(width, height)
        .min_inner_size(800.0, 600.0)
        .decorations(false)
        .resizable(true)
        .build()?;

    let data_dir = app.path().app_local_data_dir()?.join("webview-data");
    std::fs::create_dir_all(&data_dir)?;

    let toolbar_builder =
        WebviewBuilder::new("toolbar", WebviewUrl::App("index.html".into())).auto_resize();

    let _toolbar = window.add_child(
        toolbar_builder,
        LogicalPosition::new(0.0, 0.0),
        LogicalSize::new(width, TOOLBAR_HEIGHT),
    )?;

    let app_handle_for_popup = app.handle().clone();
    let home_url: Url = HOME_URL.parse()?;

    let content_builder = WebviewBuilder::new("content", WebviewUrl::External(home_url))
        .data_directory(data_dir)
        .incognito(false)
        .user_agent(DESKTOP_USER_AGENT)
        .initialization_script(CONTENT_PANIC_INIT_SCRIPT)
        .on_navigation(is_allowed_content_url)
        .on_new_window(move |url, _features| {
            if is_allowed_content_url(&url) {
                if let Some(content_wv) = app_handle_for_popup.get_webview("content") {
                    let _ = content_wv.navigate(url);
                }
            }
            NewWindowResponse::Deny
        });

    let _content = window.add_child(
        content_builder,
        LogicalPosition::new(0.0, TOOLBAR_HEIGHT),
        LogicalSize::new(width, (height - TOOLBAR_HEIGHT).max(0.0)),
    )?;

    let window_clone = window.clone();
    window.on_window_event(move |event| {
        if matches!(
            event,
            WindowEvent::Resized(_) | WindowEvent::ScaleFactorChanged { .. }
        ) {
            if let (Ok(size), Ok(scale)) = (window_clone.inner_size(), window_clone.scale_factor())
            {
                let logical_size = size.to_logical::<f64>(scale);
                if let Some(tb) = window_clone.get_webview("toolbar") {
                    let _ = tb.set_position(LogicalPosition::new(0.0, 0.0));
                    let _ = tb.set_size(LogicalSize::new(logical_size.width, TOOLBAR_HEIGHT));
                }
                if let Some(ct) = window_clone.get_webview("content") {
                    let _ = ct.set_position(LogicalPosition::new(0.0, TOOLBAR_HEIGHT));
                    let _ = ct.set_size(LogicalSize::new(
                        logical_size.width,
                        (logical_size.height - TOOLBAR_HEIGHT).max(0.0),
                    ));
                }
            }
        }
    });

    Ok(())
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    if let Err(err) = tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .invoke_handler(tauri::generate_handler![
            nav_back,
            nav_forward,
            nav_reload,
            nav_home,
            nav_to,
            nav_search,
            set_content_privacy_mode,
            trigger_boss_key
        ])
        .setup(|app| {
            setup_main_window(app)?;
            Ok(())
        })
        .run(tauri::generate_context!())
    {
        eprintln!("Error while running ITC Desktop: {err}");
    }
}
