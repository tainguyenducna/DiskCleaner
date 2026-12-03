import AppKit
import SwiftUI

/// One file of an app or of a leftover group, with an optional checkbox.
struct RelatedFileRow: View {
    let file: RelatedFile
    var isSelected: Binding<Bool>?

    var body: some View {
        HStack(spacing: 10) {
            if let isSelected {
                Toggle("", isOn: isSelected)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
            }
            if file.kind == .bundle {
                AppIcon(url: file.url, size: 20)
            } else {
                Image(systemName: file.kind.systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(file.url.deletingLastPathComponent().path.abbreviatingHome)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let note = file.matchNote {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(file.isUncertain ? .orange : .secondary)
                }
            }
            Spacer(minLength: 8)
            Text(file.sizeBytes.formattedBytes)
                .monospacedDigit()
                .foregroundStyle(file.sizeBytes >= 100_000_000 ? .primary : .secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture { isSelected?.wrappedValue.toggle() }
        .contextMenu {
            Button(L("Hiện trong Finder", "Show in Finder")) {
                NSWorkspace.shared.activateFileViewerSelecting([file.url])
            }
        }
    }
}
