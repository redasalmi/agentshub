//! Where a CLI ends a synchronized update (DEC mode 2026) in its output.

const END: &[u8] = b"\x1b[?2026l";

/// Finds the ends of updates in PTY output, including one split across
/// chunks.
#[derive(Default)]
pub(super) struct SyncEnds {
    matched: usize,
}

impl SyncEnds {
    /// Where in `bytes` the last update to end in them ends.
    pub(super) fn last(&mut self, bytes: &[u8]) -> Option<usize> {
        let mut last = None;
        let mut at = 0;
        while at < bytes.len() {
            if self.matched == 0 {
                let Some(skip) = bytes[at..].iter().position(|&byte| byte == END[0]) else {
                    break;
                };
                at += skip + 1;
                self.matched = 1;
                continue;
            }
            let byte = bytes[at];
            at += 1;
            self.matched = if byte == END[self.matched] {
                self.matched + 1
            } else {
                usize::from(byte == END[0])
            };
            if self.matched == END.len() {
                self.matched = 0;
                last = Some(at);
            }
        }
        last
    }
}
