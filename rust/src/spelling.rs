//! The app's English dictionary is ASCII. Store offsets into the original
//! asset grouped by length. Rank ties by the same frequency list as Dart.
use std::collections::HashMap;

struct Entry {
    start: usize,
    rank: usize,
}

pub(crate) struct Index {
    words: String,
    buckets: HashMap<usize, Vec<Entry>>,
}

impl Index {
    pub(crate) fn new(words: String, common: &str) -> Self {
        let ranks: HashMap<_, _> = common
            .lines()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .enumerate()
            .map(|(i, s)| (s, i))
            .collect();
        let mut buckets: HashMap<_, Vec<_>> = HashMap::new();
        let mut start = 0;
        for line in words.split_inclusive('\n') {
            let word = line.trim_end_matches(['\r', '\n']);
            if !word.is_empty() {
                buckets.entry(word.len()).or_default().push(Entry {
                    start,
                    rank: *ranks.get(word).unwrap_or(&(1 << 20)),
                });
            }
            start += line.len();
        }
        Self { words, buckets }
    }

    pub(crate) fn suggest(&self, word: &str, limit: usize) -> Vec<String> {
        let n = word.len();
        if n < 2 || limit == 0 || !word.is_ascii() {
            return vec![];
        }
        let max = if n <= 4 { 1 } else { 2 };
        let mut candidates = Vec::new();
        for len in n - max..=n + max {
            let Some(entries) = self.buckets.get(&len) else {
                continue;
            };
            // Reuse three rows for the entire bucket, instead of allocating
            // three lists for each of tens of thousands of candidate words.
            let mut rows = [vec![0; len + 1], vec![0; len + 1], vec![0; len + 1]];
            for entry in entries {
                let candidate = &self.words[entry.start..entry.start + len];
                let distance = distance(word.as_bytes(), candidate.as_bytes(), max, &mut rows);
                if distance <= max {
                    candidates.push((distance, entry.rank, candidate));
                }
            }
        }
        candidates.sort_unstable();
        candidates
            .into_iter()
            .take(limit)
            .map(|(_, _, w)| w.to_owned())
            .collect()
    }
}

// Optimal string alignment with adjacent transpositions. Cells more than
// 'max' steps from the diagonal cannot contribute to an accepted match.
fn distance(a: &[u8], b: &[u8], max: usize, rows: &mut [Vec<usize>; 3]) -> usize {
    let [mut older, mut prev, mut row] = rows.each_mut();
    for (j, value) in prev.iter_mut().enumerate() {
        *value = j;
    }
    for i in 1..=a.len() {
        let left = i.saturating_sub(max).max(1);
        let right = b.len().min(i + max);
        row[left - 1] = if left == 1 { i } else { max + 1 };
        if right < b.len() {
            row[right + 1] = max + 1;
        }
        let mut best = max + 1;
        for j in left..=right {
            let cost = usize::from(a[i - 1] != b[j - 1]);
            let mut d = (prev[j] + 1).min(row[j - 1] + 1).min(prev[j - 1] + cost);
            if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                d = d.min(older[j - 2] + 1);
            }
            best = best.min(d);
            row[j] = d;
        }
        if best > max {
            return max + 1;
        }
        (older, prev, row) = (prev, row, older);
    }
    prev[b.len()]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn handles_transpositions_frequency_and_limits() {
        let index = Index::new("act\ncat\ncut\ndog\nreceive".into(), "cut\ncat");
        assert_eq!(index.suggest("cot", 2), ["cut", "cat"]);
        assert_eq!(index.suggest("cta", 1), ["cat"]);
        assert_eq!(index.suggest("recieve", 5), ["receive"]);
        assert!(index.suggest("ca", 0).is_empty());
        assert!(index.suggest("q", 5).is_empty());
    }

    #[test]
    fn shipped_dictionary() {
        let index = Index::new(
            include_str!("../../assets/dictionaries/en_words.txt").into(),
            include_str!("../../assets/dictionaries/en_common.txt"),
        );
        assert_eq!(index.suggest("definately", 1), ["definitely"]);
    }
}
