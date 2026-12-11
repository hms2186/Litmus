// Extracts the text of a textbook PDF into the format the curriculum compiler reads (Curriculum/pdf_text/<name>.txt):
//
//   ===== PDF_PAGE 1 LABEL 1 =====
//   <text of the page>
//
//   ===== PDF_PAGE 2 LABEL 2 =====
//   ...
//
// PDF_PAGE is the position of the page in the file (1-based). LABEL is the page label stored in the PDF, normally the
// printed page number. The compiler's `detect-sources` works out the offset between the two.
//
// Usage (macOS only, uses PDFKit, nothing to install):
//   swiftc -O Tools/extract_pdf_text.swift -o /tmp/extract_pdf_text
//   /tmp/extract_pdf_text path/to/fees101.pdf > Curriculum/pdf_text/fees101.txt
// Then:  python3 -I Tools/compile_curriculum.py detect-sources
//
// Read the output before you trust it: a scanned PDF has no text, and a page of figures can come out as short broken lines.
import Foundation
import PDFKit

guard CommandLine.arguments.count == 2, let document = PDFDocument(url: URL(fileURLWithPath: CommandLine.arguments[1])) else {
    FileHandle.standardError.write(Data("usage: extract_pdf_text <file.pdf>\n".utf8))
    exit(2)
}
var empty = 0
var out = ""
for index in 0..<document.pageCount {
    guard let page = document.page(at: index) else { continue }
    let text = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { empty += 1 }
    out += "===== PDF_PAGE \(index + 1) LABEL \(page.label ?? String(index + 1)) =====\n\(text)\n\n"
}
FileHandle.standardOutput.write(Data(out.utf8))
FileHandle.standardError.write(Data("\(document.pageCount) pages, \(empty) without text\n".utf8))
