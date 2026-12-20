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
    if path.is_empty() {
        return doc
            .select(&selector("a.halim-thumb"))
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
                Some(json!({"slug":slug,"title":a.attr("title")?,"poster":poster,
                    "latest":label(".episode"),"original":label(".original_title")}))
            })
            .collect();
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
        let html = self
            .client
            .get(format!("{ROOT}/{path}"))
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
        if !key(slug) || !self.rows("").await?.iter().any(|m| m["slug"] == slug) {
            return Err(Code::NOT_FOUND);
        }
        self.rows(slug).await
    }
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
#[tokio::main]
async fn main() {
    let client = reqwest::Client::builder()
        .redirect(reqwest::redirect::Policy::none())
        .timeout(Duration::from_secs(12))
        .build()
        .unwrap();
    let app = Router::new()
        .route("/movies", get(catalog))
        .route("/movies/{slug}", get(episodes))
        .route("/movies/{slug}/{chapter}/{sv}", get(choices))
        .with_state(Arc::new(Store {
            client,
            cache: Mutex::default(),
        }));
    let addr = std::env::var("TUTIEN_BIND").unwrap_or_else(|_| "127.0.0.1:8787".into());
    let listener = tokio::net::TcpListener::bind(&addr).await.unwrap();
    println!("Tu Tien API http://{addr}");
    axum::serve(listener, app).await.unwrap()
}
#[test]
fn valid_episode_only() {
    let html = r#"<a data-ep="tap-1" data-sv="1" data-post-id="59" href="https://hhpanda.st/watch-test/tap-1-sv1.html"></a>"#;
    assert_eq!(parse("test", html)[0]["post"], 59);
    assert!(parse("other", html).is_empty());
    assert!(!key("../admin"));
}
