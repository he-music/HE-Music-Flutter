use std::{slice, sync::OnceLock};

use icu_collator::{Collator, CollatorBorrowed, options::CollatorOptions};
use icu_locale_core::locale;

static SONG_COLLATOR: OnceLock<CollatorBorrowed<'static>> = OnceLock::new();
static CHAPTER_COLLATOR: OnceLock<CollatorBorrowed<'static>> = OnceLock::new();

/// Compares two Dart strings using the compiled ICU4X collation data.
///
/// # Safety
/// Each pointer must be non-null and aligned, and point to its declared number
/// of initialized UTF-16 code units in one allocation (even for empty input).
#[unsafe(no_mangle)]
pub unsafe extern "C" fn he_music_compare_zh_utf16(
    left: *const u16,
    left_length: usize,
    right: *const u16,
    right_length: usize,
    numeric: u8,
) -> i32 {
    let collator = if numeric == 0 {
        SONG_COLLATOR.get_or_init(|| {
            Collator::try_new(locale!("zh-CN").into(), CollatorOptions::default())
                .expect("compiled zh-CN collation data")
        })
    } else {
        CHAPTER_COLLATOR.get_or_init(|| {
            Collator::try_new(
                locale!("zh-CN-u-kn-true").into(),
                CollatorOptions::default(),
            )
            .expect("compiled zh-CN numeric collation data")
        })
    };
    let left = unsafe { slice::from_raw_parts(left, left_length) };
    let right = unsafe { slice::from_raw_parts(right, right_length) };
    collator.compare_utf16(left, right) as i32
}
