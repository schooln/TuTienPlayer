#![cfg_attr(all(feature = "desktop", windows), windows_subsystem = "windows")]
#[cfg(feature = "desktop")]
mod desktop;
#[cfg(feature = "desktop")]
fn main() {
    desktop::run();
}
use axum::{
    Json, Router,
    extract::{Path, State},
    http::StatusCode as Code,
    routing::get,
};
use scraper::{Html, Selector};
use serde_json::{Value, json};
use std::{
    collections::{HashMap, HashSet},
    sync::Arc,
    time::{Duration, Instant},
};
use tokio::sync::Mutex;

type Rows = Vec<Value>;
type Api = Result<Json<Rows>, Code>;
const ROOT: &str = "https://hhpanda.st";
struct Store {
    client: reqwest::Client,
    cache: Mutex<HashMap<String, (Instant, Rows)>>,
}
fn key(s: &str) -> bool {
    !s.is_empty()
        && s.len() < 160
        && s.bytes()
            .all(|c| c.is_ascii_alphanumeric() || c == b'-' || c == b'_')
}
fn parse(path: &str, html: &str) -> Rows {
    let doc = Html::parse_document(html);
    let selector = |s| Selector::parse(s).unwrap();
    let mut seen = HashSet::new();
    if path.is_empty() || path.starts_with("list:") {
        let css = if path == "list:trending" {
            "a.halim-trending-link"
        } else {
            "a.halim-thumb, a.schedule-item"
        };
        let mut films:Rows=doc
            .select(&selector(css))
            .filter_map(|a| {
                let slug = a
                    .attr("href")?
                    .strip_prefix("https://hhpanda.st/")?
                    .trim_end_matches('/');
                if !key(slug) || !seen.insert(slug) {
                    return None;
                }
                let poster = a
                    .select(&selector("img"))
                    .next()
                    .and_then(|i| i.attr("src"))
                    .filter(|u| u.starts_with("https://hhpanda.st/"));
                let label = |css| {
                    a.select(&selector(css))
                        .next()
                        .map(|v| v.text().collect::<String>().trim().to_owned())
                };
                Some(json!({"slug":slug,"title":a.attr("title").map(str::to_owned).or_else(||label(".schedule-title"))?,"poster":poster,
                    "latest":label(".episode").or_else(||label(".early-time-sticker")),"original":label(".original_title")}))
            })
            .collect();
        if path.starts_with("list:") {
            let pages = doc
                .select(&selector("a[href*='/page/']"))
                .filter_map(|a| {
                    a.attr("href")?
                        .trim_end_matches('/')
                        .rsplit('/')
                        .next()?
                        .parse::<u16>()
                        .ok()
                })
                .max()
                .unwrap_or(1);
            if let Some(first) = films.first_mut() {
                first["pages"] = json!(pages);
            }
        }
        return films;
    }
    if path.ends_with(".html") {
        return doc
            .select(&selector(".get-eps[data-type]"))
            .filter_map(|a| {
                let id = a.attr("data-type")?;
                if !key(id) || !seen.insert(id) {
                    return None;
                }
                Some(json!({"type":id,"title":a.text().collect::<String>().trim()}))
            })
            .collect();
    }
    let mut episodes: Rows = doc.select(&selector("a[data-post-id][data-ep][data-sv]")).filter_map(|a|{
 let chapter=a.attr("data-ep")?;
 let sv=a.attr("data-sv")?.parse::<u32>().ok()?;
 let post=a.attr("data-post-id")?.parse::<u64>().ok()?;
 let page=a.attr("href")?.strip_prefix("https://hhpanda.st/")?;
 if !key(chapter)||!seen.insert(page)||page!=format!("watch-{path}/{chapter}-sv{sv}.html"){return None}
 Some(json!({"post":post,"chapter":chapter,"sv":sv,"title":a.attr("title").unwrap_or(chapter)}))
 }).collect();
    if let Some(first) = episodes.first_mut() {
        let genres: Vec<_> = doc
            .select(&selector("a[rel=tag][href*='/the-loai/']"))
            .map(|a| a.text().collect::<String>())
            .take(5)
            .collect();
        let synopsis = doc
            .select(&selector(".entry-content article p"))
            .flat_map(|p| p.text())
            .collect::<Vec<_>>()
            .join(" ");
        first["genres"] = json!(genres);
        first["synopsis"] = json!(synopsis.trim().chars().take(700).collect::<String>());
    }
    episodes
}
impl Store {
    async fn rows(&self, path: &str) -> Result<Rows, Code> {
        if let Some((time, data)) = self.cache.lock().await.get(path) {
            if time.elapsed() < Duration::from_secs(600) {
                return Ok(data.clone());
            }
        }
        let target = path.strip_prefix("list:").unwrap_or(path);
        let req = if let Some(day) = target.strip_prefix("day:") {
            self.client
                .post(format!("{ROOT}/wp-admin/admin-ajax.php"))
                .form(&[
                    ("action", "dox_schedule_page"),
                    ("date", day),
                    ("type", "page"),
                ])
        } else {
            let route = if target == "trending" { "" } else { target };
            self.client.get(format!("{ROOT}/{route}"))
        };
        let html = req
            .send()
            .await
            .and_then(|r| r.error_for_status())
            .map_err(|_| Code::BAD_GATEWAY)?
            .text()
            .await
            .map_err(|_| Code::BAD_GATEWAY)?;
        let rows = parse(path, &html);
        if rows.is_empty() {
            return Err(Code::BAD_GATEWAY);
        }
        let mut cache = self.cache.lock().await;
        if cache.len() >= 200 {
            cache.clear()
        }
        cache.insert(path.into(), (Instant::now(), rows.clone()));
        Ok(rows)
    }
    async fn episodes(&self, slug: &str) -> Result<Rows, Code> {
        if !key(slug) {
            return Err(Code::NOT_FOUND);
        }
        self.rows(slug).await
    }
}
const CATEGORIES: &[(&str, &str, &str)] = &[
    ("all", "Tất cả", ""),
    ("trending", "Thịnh hành", "trending"),
    ("new", "Mới cập nhật", "moi-cap-nhat"),
    ("done", "Hoàn thành", "hoan-thanh"),
    ("top", "Xem nhiều", "most-viewed"),
    ("cn", "Trung Quốc", "country/trung-quoc"),
    ("tu-tien", "Tu Tiên", "the-loai/tu-tien"),
    ("kiem-hiep", "Kiếm Hiệp", "the-loai/kiem-hiep"),
    ("co-trang", "Cổ Trang", "the-loai/co-trang"),
    ("huyen-huyen", "Huyền Huyễn", "the-loai/huyen-huyen"),
    ("khoa-huyen", "Khoa Huyễn", "the-loai/khoa-huyen"),
    ("ky-ao", "Kỳ Ảo", "the-loai/ky-ao"),
    ("huyen-nghi", "Huyền Nghi", "the-loai/huyen-nghi"),
    ("canh-ky", "Cạnh Kỹ", "the-loai/canh-ky"),
    ("da-su", "Dã Sử", "the-loai/da-su"),
    ("do-thi", "Đô Thị", "the-loai/do-thi"),
    ("dong-nhan", "Đồng Nhân", "the-loai/dong-nhan"),
    ("day0", "Thứ hai", "day:thu-2"),
    ("day1", "Thứ ba", "day:thu-3"),
    ("day2", "Thứ tư", "day:thu-4"),
    ("day3", "Thứ năm", "day:thu-5"),
    ("day4", "Thứ sáu", "day:thu-6"),
    ("day5", "Thứ bảy", "day:thu-7"),
    ("day6", "Chủ nhật", "day:chu-nhat"),
];
async fn categories() -> Json<Rows> {
    Json(CATEGORIES.iter().map(|(id,name,path)|json!({"id":id,"title":name,"schedule":path.starts_with("day:")})).collect())
}
async fn listing(State(db): State<Arc<Store>>, Path((id, n)): Path<(String, u16)>) -> Api {
    let (_, _, path) = CATEGORIES
        .iter()
        .find(|(k, _, _)| *k == id)
        .ok_or(Code::NOT_FOUND)?;
    if n == 0 || n > 500 {
        return Err(Code::NOT_FOUND);
    }
    if n > 1 && (*path == "trending" || path.starts_with("day:")) {
        return Ok(Json(vec![]));
    }
    let base = if path.is_empty() {
        String::new()
    } else {
        format!("{path}/")
    };
    let route = if n == 1 {
        path.to_string()
    } else {
        format!("{base}page/{n}")
    };
    db.rows(&format!("list:{route}")).await.map(Json)
}
async fn catalog(State(db): State<Arc<Store>>) -> Api {
    db.rows("").await.map(Json)
}
async fn episodes(State(db): State<Arc<Store>>, Path(slug): Path<String>) -> Api {
    db.episodes(&slug).await.map(Json)
}
async fn choices(
    State(db): State<Arc<Store>>,
    Path((slug, chapter, sv)): Path<(String, String, u32)>,
) -> Api {
    let eps = db.episodes(&slug).await?;
    let ep = eps
        .iter()
        .find(|e| e["chapter"] == chapter && e["sv"] == sv)
        .ok_or(Code::NOT_FOUND)?;
    let mut rows = db
        .rows(&format!("watch-{slug}/{chapter}-sv{sv}.html"))
        .await?;
    for r in &mut rows {
        r["post"] = ep["post"].clone();
        r["chapter"] = json!(chapter);
        r["sv"] = json!(sv);
    }
    Ok(Json(rows))
}
pub(crate) fn router() -> Router {
    let client = reqwest::Client::builder()
        .redirect(reqwest::redirect::Policy::none())
        .timeout(Duration::from_secs(12))
        .build()
        .unwrap();
    Router::new()
        .route("/categories", get(categories))
        .route("/categories/{id}/{page}", get(listing))
        .route("/movies", get(catalog))
        .route("/movies/{slug}", get(episodes))
        .route("/movies/{slug}/{chapter}/{sv}", get(choices))
        .with_state(Arc::new(Store {
            client,
            cache: Mutex::default(),
        }))
}
#[cfg(not(feature = "desktop"))]
#[tokio::main]
async fn main() {
    let app = router();
    let addr = std::env::var("TUTIEN_BIND").unwrap_or_else(|_| "127.0.0.1:8787".into());
    let listener = tokio::net::TcpListener::bind(&addr).await.unwrap();
    println!("Tu Tien API http://{addr}");
    axum::serve(listener, app).await.unwrap()
}
#[test]
fn catalog_pages_and_schedule() {
    let films = parse(
        "list:all",
        r#"<a class="halim-thumb" title="Test" href="https://hhpanda.st/test"></a><a href="https://hhpanda.st/page/25">25</a>"#,
    );
    assert_eq!(films[0]["pages"], 25);
    let day = parse(
        "list:day:thu-2",
        r#"<a class="schedule-item" href="https://hhpanda.st/test"><h3 class="schedule-title">Test</h3></a>"#,
    );
    assert_eq!(day[0]["title"], "Test");
}
#[test]
fn valid_episode_only() {
    let html = r#"<a data-ep="tap-1" data-sv="1" data-post-id="59" href="https://hhpanda.st/watch-test/tap-1-sv1.html"></a>"#;
    assert_eq!(parse("test", html)[0]["post"], 59);
    assert!(parse("other", html).is_empty());
    assert!(!key("../admin"));
}
