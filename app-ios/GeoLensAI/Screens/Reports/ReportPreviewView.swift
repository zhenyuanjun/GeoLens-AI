import SwiftUI

struct ReportPreviewView: View {
    let sample: SamplePreview

    var body: some View {
        AIReportView(report: AIReportMapper.report(from: sample))
    }
}
