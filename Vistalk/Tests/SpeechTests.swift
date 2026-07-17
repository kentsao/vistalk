import Foundation
import Testing

@testable import Vistalk

struct TranscriptMergeTests {
    @Test func dictationAloneUsedVerbatim() {
        #expect(mergeTranscript(typed: "", transcript: "The dog runs.") == "The dog runs.")
    }

    @Test func dictationAppendsToTypedText() {
        #expect(
            mergeTranscript(typed: "A busy cafe.", transcript: "People are waiting.")
                == "A busy cafe. People are waiting.")
    }

    @Test func whitespaceIsNormalizedAtTheSeam() {
        #expect(
            mergeTranscript(typed: "A busy cafe.  \n", transcript: "  People wait.")
                == "A busy cafe. People wait.")
    }

    @Test func emptyTranscriptKeepsTypedText() {
        #expect(mergeTranscript(typed: "Typed only.", transcript: "  ") == "Typed only.")
    }
}
