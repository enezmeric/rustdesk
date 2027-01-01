//! Requests of the main window to our own site over the TLS of Windows. Dart and Rustls only know the
//! root certificates that Windows has already stored; a fresh Windows stores most of them, also the
//! one of our site, when its own check of a certificate needs them for the first time. Dart asks here
//! when it does not accept the certificate. This check is as strict as the other one.

use super::release;
use hbb_common::{
    bail,
    base64::{engine::general_purpose::STANDARD, Engine as _},
    log,
    serde_json::{self, json, Value},
    tls::TlsType,
    ResultType,
};
use reqwest::{
    header::{CONTENT_ENCODING, ETAG},
    Method,
};
use serde_derive::Deserialize;
use std::{collections::HashMap, io::Read, time::Duration};

/// Windows may have to download the root certificate first.
const TIMEOUT: Duration = Duration::from_secs(30);
/// More than the feed or a picture may have.
const MAX_BYTES: u64 = 1024 * 1024;

#[derive(Deserialize)]
struct Request {
    method: String,
    url: String,
    headers: HashMap<String, String>,
    body: String,
    /// How many bytes of the answer are wanted at most.
    max: u64,
}

/// `request` and the answer are JSON, see flutter/lib/adadesk/site_client.dart. The body comes in
/// base64, and not at all if it is too long.
pub fn answer(request: &str) -> String {
    fetch(request)
        .unwrap_or_else(|err| json!({ "error": format!("{err:#}") }))
        .to_string()
}

fn fetch(request: &str) -> ResultType<Value> {
    let request: Request = serde_json::from_str(request)?;
    if !release::is_our_address(&request.url) {
        bail!("not an address of our site");
    }
    let method = match request.method.as_str() {
        "GET" => Method::GET,
        "POST" => Method::POST,
        _ => bail!("unknown method"),
    };
    let client = crate::hbbs_http::create_http_client_without_redirects(
        TlsType::NativeTls,
        TIMEOUT,
        TIMEOUT,
    );
    let mut builder = client.request(method, &request.url);
    for (name, value) in &request.headers {
        builder = builder.header(name, value);
    }
    if !request.body.is_empty() {
        builder = builder.body(request.body);
    }
    let response = builder.send()?;
    // Without a usable proxy setting the client is a default one, which follows redirects by itself.
    if !release::is_same_url(&request.url, response.url()) {
        bail!("redirected without being asked");
    }
    let status = response.status().as_u16();
    let tag = response
        .headers()
        .get(ETAG)
        .and_then(|tag| tag.to_str().ok())
        .map(str::to_owned);
    if response.headers().contains_key(CONTENT_ENCODING) {
        bail!("the answer is in an unknown encoding");
    }
    let max = request.max.min(MAX_BYTES);
    let mut body = Vec::new();
    response.take(max + 1).read_to_end(&mut body)?;
    let body = (body.len() as u64 <= max).then(|| STANDARD.encode(&body));
    Ok(json!({ "status": status, "tag": tag, "body": body }))
}

/// A line of the main window for the log, such as why the feed did not come.
pub fn note(text: &str) {
    let text: String = text
        .chars()
        .take(300)
        .map(|c| if c.is_control() { ' ' } else { c })
        .collect();
    log::warn!("Adadesk site: {text}");
}
