use serde::{Deserialize, Serialize};
use std::fmt;

/// Increment when NormalizedBook fields or the parsers' output change. Flutter compares this to invalidate cache.
pub const NORMALIZED_BOOK_SCHEMA_VERSION: u32 = 10;

/// Safety limits for parsing.
pub const MAX_FILE_SIZE: u64 = 500 * 1024 * 1024; // 500 MB
pub const MAX_CHAPTER_SIZE: usize = 10 * 1024 * 1024; // 10 MB
pub const MAX_IMAGE_SIZE: usize = 50 * 1024 * 1024; // 50 MB
pub const MAX_EXTRACTED_FILES: usize = 5000; // max files in a ZIP archive
/// Zip bomb threshold: ratio of uncompressed/compressed size
pub const MAX_COMPRESSION_RATIO: u64 = 100;

impl BookFormat {}

/// Book format detected by extension or content sniffing.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum BookFormat {
    Fb2,
    Epub,
    Txt,
    Docx,
    Rtf,
    Mobi,
    Azw3,
    Prc,
    Pdf,
    Djvu,
    Cbr,
    Cbz,
    Unknown,
}

impl BookFormat {
    pub fn as_str(&self) -> &'static str {
        match self {
            BookFormat::Fb2 => "fb2",
            BookFormat::Epub => "epub",
            BookFormat::Txt => "txt",
            BookFormat::Docx => "docx",
            BookFormat::Rtf => "rtf",
            BookFormat::Mobi => "mobi",
            BookFormat::Azw3 => "azw3",
            BookFormat::Prc => "prc",
            BookFormat::Pdf => "pdf",
            BookFormat::Djvu => "djvu",
            BookFormat::Cbr => "cbr",
            BookFormat::Cbz => "cbz",
            BookFormat::Unknown => "unknown",
        }
    }

    pub fn from_ext(ext: &str) -> Self {
        match ext.to_lowercase().as_str() {
            "fb2" | "fb2.zip" | "zip" => BookFormat::Fb2,
            "epub" => BookFormat::Epub,
            "txt" => BookFormat::Txt,
            "docx" | "docm" => BookFormat::Docx,
            "rtf" => BookFormat::Rtf,
            "mobi" => BookFormat::Mobi,
            "azw3" | "azw" => BookFormat::Azw3,
            "prc" => BookFormat::Prc,
            "pdf" => BookFormat::Pdf,
            "djvu" | "djv" => BookFormat::Djvu,
            "cbr" => BookFormat::Cbr,
            "cbz" => BookFormat::Cbz,
            _ => BookFormat::Unknown,
        }
    }
}

impl fmt::Display for BookFormat {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

/// СoreError — единый тип ошибок для glibusta_core.
#[derive(Debug)]
pub enum CoreError {
    UnsupportedFormat(String),
    InvalidArchive(String),
    EncodingFailed(String),
    ParserFailed(String),
    BookEmpty(String),
    CoverNotFound,
    IoError(String),
    FeatureDisabled(String),
}

impl fmt::Display for CoreError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            CoreError::UnsupportedFormat(msg) => write!(f, "Unsupported format: {}", msg),
            CoreError::InvalidArchive(msg) => write!(f, "Invalid archive: {}", msg),
            CoreError::EncodingFailed(msg) => write!(f, "Encoding detection failed: {}", msg),
            CoreError::ParserFailed(msg) => write!(f, "Parser error: {}", msg),
            CoreError::BookEmpty(msg) => write!(f, "Book is empty: {}", msg),
            CoreError::CoverNotFound => write!(f, "Cover not found"),
            CoreError::IoError(msg) => write!(f, "IO error: {}", msg),
            CoreError::FeatureDisabled(msg) => write!(f, "Feature disabled: {}", msg),
        }
    }
}

impl std::error::Error for CoreError {}

impl From<std::io::Error> for CoreError {
    fn from(e: std::io::Error) -> Self {
        CoreError::IoError(e.to_string())
    }
}

/// TOC entry for navigation.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TocEntry {
    pub title: String,
    /// Chapter index (0-based) or -1 for non-chapter entries.
    pub chapter_index: i32,
    /// Nested sub-entries.
    #[serde(default)]
    pub children: Vec<TocEntry>,
}

/// An embedded image extracted from the book.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct EmbeddedImage {
    /// Identifier (filename or URL reference).
    pub id: String,
    /// MIME type (e.g. "image/jpeg").
    pub media_type: String,
    /// Raw image bytes.
    pub data: Vec<u8>,
}

/// Non-fatal warning from parsing.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ParseWarning {
    pub message: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum BlockType {
    Paragraph,
    Heading,
    Image,
    Quote,
    Footnote,
    Separator,
    Table,
    List,
    Epigraph,
    Poem,
    Cite,
    TextAuthor,
    Subtitle,
    ListItem,
    Preformatted,
}

impl BlockType {
    pub fn as_str(&self) -> &'static str {
        match self {
            BlockType::Paragraph => "paragraph",
            BlockType::Heading => "heading",
            BlockType::Image => "image",
            BlockType::Quote => "quote",
            BlockType::Footnote => "footnote",
            BlockType::Separator => "separator",
            BlockType::Table => "table",
            BlockType::List => "list",
            BlockType::Epigraph => "epigraph",
            BlockType::Poem => "poem",
            BlockType::Cite => "cite",
            BlockType::TextAuthor => "textAuthor",
            BlockType::Subtitle => "subtitle",
            BlockType::ListItem => "listItem",
            BlockType::Preformatted => "preformatted",
        }
    }

    #[allow(clippy::should_implement_trait)]
    pub fn from_str(s: &str) -> Self {
        match s {
            "heading" => BlockType::Heading,
            "image" => BlockType::Image,
            "quote" => BlockType::Quote,
            "footnote" => BlockType::Footnote,
            "separator" => BlockType::Separator,
            "table" => BlockType::Table,
            "list" => BlockType::List,
            "epigraph" => BlockType::Epigraph,
            "poem" => BlockType::Poem,
            "cite" => BlockType::Cite,
            "textAuthor" => BlockType::TextAuthor,
            "subtitle" => BlockType::Subtitle,
            "listItem" => BlockType::ListItem,
            "preformatted" => BlockType::Preformatted,
            _ => BlockType::Paragraph,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RichSpan {
    pub text: String,
    pub bold: bool,
    pub italic: bool,
    pub superscript: bool,
    #[serde(default)]
    pub subscript: bool,
    #[serde(default)]
    pub strikethrough: bool,
    #[serde(default)]
    pub code: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub style_name: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub href: Option<String>,
    #[serde(default)]
    pub line_break: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ReaderBlock {
    pub index: i32,
    pub text: String,
    #[serde(rename = "type")]
    pub block_type: BlockType,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image_url: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub note_ref: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub rich_spans: Option<Vec<RichSpan>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub heading_level: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ordered: Option<bool>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub list_items: Option<Vec<ReaderBlock>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub table_rows: Option<Vec<Vec<String>>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image_alt: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub text_indent: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub text_align: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub note_id: Option<String>,
    #[serde(default)]
    pub page_break_before: bool,
    #[serde(default)]
    pub page_break_inside_avoid: bool,
    #[serde(default)]
    pub has_drop_cap: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReaderChapter {
    pub index: i32,
    pub title: String,
    pub blocks: Vec<ReaderBlock>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NormalizedBook {
    pub id: String,
    pub title: String,
    pub authors: Vec<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cover_url: Option<String>,
    #[serde(default)]
    pub chapters: Vec<ReaderChapter>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub metadata: Option<serde_json::Value>,
    /// JSON-serialized metadata for Dart-side access
    #[serde(skip_serializing_if = "Option::is_none")]
    pub metadata_json: Option<String>,
    /// New fields
    pub book_format: BookFormat,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub language: Option<String>,
    #[serde(default)]
    pub warnings: Vec<ParseWarning>,
    #[serde(default)]
    pub images: Vec<EmbeddedImage>,
    #[serde(default)]
    pub toc: Vec<TocEntry>,
}

impl NormalizedBook {
    pub fn to_json_string(&self) -> anyhow::Result<String> {
        Ok(serde_json::to_string(self)?)
    }

    pub fn from_json_str(json: &str) -> anyhow::Result<Self> {
        Ok(serde_json::from_str(json)?)
    }

    /// Compute content_hash per chapter for stable anchors during reparse.
    pub fn chapter_hashes(&self) -> Vec<(i32, String)> {
        self.chapters
            .iter()
            .map(|ch| {
                let mut content = Vec::new();
                append_hash_part(&mut content, &ch.title);
                for b in &ch.blocks {
                    append_hash_part(&mut content, &b.text);
                }
                (ch.index, stable_short_hash(&content))
            })
            .collect()
    }

    /// RCE-15.2: Stable chapter ID from title + content.
    pub fn chapter_id(&self, chapter_index: usize) -> String {
        if let Some(ch) = self.chapters.get(chapter_index) {
            let mut content = Vec::new();
            append_hash_part(&mut content, &self.title);
            append_hash_part(&mut content, &ch.title);
            content.extend_from_slice(&(ch.blocks.len() as u64).to_le_bytes());
            for block in &ch.blocks {
                append_hash_part(&mut content, &block.text);
            }
            format!("ch_{}", stable_short_hash(&content))
        } else {
            format!("ch_missing_{}", chapter_index)
        }
    }
}

fn append_hash_part(output: &mut Vec<u8>, value: &str) {
    output.extend_from_slice(&(value.len() as u64).to_le_bytes());
    output.extend_from_slice(value.as_bytes());
}

fn stable_short_hash(bytes: &[u8]) -> String {
    crate::book::sha256_hex(bytes)[..16].to_string()
}

// ---------------------------------------------------------------------------
// RCE-4.1: Cache manifest for rapid cache hit/miss
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// RCE-5.2: Search match result
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// RCE-20: Text normalization modes
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// RCE-18.2: Chapter language detection result
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// RCE-22: Import report
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// RCE-21: Reading order validator
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// RCE-10: Asset metadata
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// RCE-27: Parser events (structured logging)
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// RCE-9.3: Footnote model
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Footnote {
    pub id: String,
    pub number: usize,
    pub content_blocks: Vec<ReaderBlock>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub back_ref: Option<String>,
}

// ---------------------------------------------------------------------------
// RCE-16: Book diff after reparse
// ---------------------------------------------------------------------------
