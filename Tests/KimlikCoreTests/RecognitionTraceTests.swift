import Foundation
import KimlikCore
import Synchronization
import Testing

struct RecognitionTraceTests {
    @Test func traceDefaultsAndDuration() {
        var trace = RecognitionTrace()
        #expect(RecognitionTrace.Step.allCases.allSatisfy { trace[$0].state == .skipped })
        trace.record(.visionOCR, state: .running)
        #expect(trace.isRunning)
        trace.record(.visionOCR, state: .done, duration: .milliseconds(12))
        #expect(!trace.isRunning)
        #expect(trace[.visionOCR].duration == .milliseconds(12))
    }

    @Test func heuristicSkipsModel() async {
        let traces = Mutex<[RecognitionTrace]>([])
        let info = await DocumentRecognition.recognize(["Passport"], report: { trace in
            traces.withLock { $0.append(trace) }
        }, classifier: { _ in Issue.record("Heuristic must skip the model"); return nil })
        #expect(info?.docType == .passport)
        let final = traces.withLock { $0.last }
        #expect(final?[.mrzParse].state == .done)
        #expect(final?[.modelClassify].state == .skipped)
    }

    @Test func modelSuccessAndFailure() async {
        for succeeds in [true, false] {
            let traces = Mutex<[RecognitionTrace]>([])
            _ = await DocumentRecognition.recognize(["Unknown document heading"], report: { trace in
                traces.withLock { $0.append(trace) }
            }, classifier: { _ in succeeds ? CardInfo(docType: .idCard) : nil })
            let recorded = traces.withLock { $0 }
            #expect(recorded.contains { $0[.modelClassify].state == .running })
            #expect(recorded.last?[.modelClassify].state == (succeeds ? .done : .failed))
            #expect(recorded.last?[.modelClassify].duration ?? .zero >= .zero)
            #expect(recorded.last?.isRunning == false)
        }
    }

    @Test func disabledModelIsSkipped() async {
        let traces = Mutex<[RecognitionTrace]>([])
        _ = await DocumentRecognition.recognize(["Unknown document heading"], useModel: false, report: { trace in
            traces.withLock { $0.append(trace) }
        }, classifier: { _ in Issue.record("Disabled model must be skipped"); return nil })
        #expect(traces.withLock { $0.last?[.modelClassify].state } == .skipped)
    }

    @Test func cancelledModelStopsRunning() async {
        let (stream, continuation) = AsyncStream<RecognitionTrace>.makeStream()
        let job = Task {
            await DocumentRecognition.recognize(["Unknown document heading"], report: { continuation.yield($0) },
                                                classifier: { _ in
                try? await Task.sleep(for: .seconds(30))
                return nil
            })
        }
        var iterator = stream.makeAsyncIterator()
        while let trace = await iterator.next() {
            if trace[.modelClassify].state == .running { break }
        }
        job.cancel()
        #expect(await job.value == nil)
        continuation.finish()
        var final: RecognitionTrace?
        while let trace = await iterator.next() { final = trace }
        #expect(final?[.modelClassify].state == .failed)
        #expect(final?.isRunning == false)
    }

    @Test func mrzPreservesOCRTraceAndSkipsModel() async {
        var initial = RecognitionTrace()
        initial.record(.visionOCR, state: .done, duration: .milliseconds(42))
        let traces = Mutex<[RecognitionTrace]>([])
        let lines = ["P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<",
                     "L898902C36UTO7408122F1204159ZE184226B<<<<<10"]
        let info = await DocumentRecognition.recognize(lines, trace: initial, report: { trace in
            traces.withLock { $0.append(trace) }
        }, classifier: { _ in Issue.record("MRZ must skip the model"); return nil })
        #expect(info?.docType == .passport)
        let final = traces.withLock { $0.last }
        #expect(final?[.visionOCR].duration == .milliseconds(42))
        #expect(final?[.mrzParse].state == .done)
        #expect(final?[.modelClassify].state == .skipped)
    }

}
