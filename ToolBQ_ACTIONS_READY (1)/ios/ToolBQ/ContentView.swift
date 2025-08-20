import SwiftUI
import PhotosUI
import AVFoundation
import UIKit

struct ContentView: View {
    @State private var pickedItem: PhotosPickerItem?
    @State private var inputURL: URL?
    @State private var exportURL: URL?
    
    enum CutPreset: Int, CaseIterable, Identifiable {
        case p1 = 60, p2 = 120, p3 = 180, p4 = 240, p5 = 300
        var id: Int { rawValue }
        var label: String {
            switch self {
            case .p1: return "1 phút"
            case .p2: return "2 phút"
            case .p3: return "3 phút"
            case .p4: return "4 phút"
            case .p5: return "5 phút"
            }
        }
    }
    
    @State private var preset: CutPreset = .p1
    @State private var showHLine = true
    @State private var showVLine = true
    @State private var showChevronL = true
    @State private var showChevronR = true
    @State private var showBlinkCircle = true
    
    @State private var logoImage: UIImage?
    @State private var logoText: String = "Tool BQ"
    @State private var isExporting = false
    @State private var progress: Double = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("Tool BQ").font(.title2).bold()
                
                PhotosPicker(selection: $pickedItem, matching: .videos) {
                    Text(inputURL == nil ? "Chọn video" : "Đã chọn: \(inputURL!.lastPathComponent)")
                        .font(.headline)
                }
                .onChange(of: pickedItem) { _, newValue in
                    Task {
                        if let data = try? await newValue?.loadTransferable(type: Data.self),
                           let tmp = try? TemporaryFile.write(data: data, ext: "mov") {
                            inputURL = tmp
                        }
                    }
                }
                
                Picker("Thời lượng cắt", selection: $preset) {
                    ForEach(CutPreset.allCases) { p in Text(p.label).tag(p) }
                }
                .pickerStyle(.segmented)
                
                Toggle("Gạch ngang", isOn: $showHLine)
                Toggle("Gạch dọc", isOn: $showVLine)
                Toggle("Hiện “<” chạy", isOn: $showChevronL)
                Toggle("Hiện “>” chạy", isOn: $showChevronR)
                Toggle("Chấm tròn nhấp nháy 3s mỗi 10s", isOn: $showBlinkCircle)
                
                HStack {
                    Button("Chọn ảnh logo") {
                        ImagePicker.pick { img in logoImage = img }
                    }
                    TextField("Logo chữ góc trái (mờ)", text: $logoText)
                        .textFieldStyle(.roundedBorder)
                }
                
                Button {
                    guard let inputURL else { return }
                    isExporting = true
                    progress = 0
                    Task {
                        do {
                            let out = try await VideoEditor.exportEditedVideo(
                                inputURL: inputURL,
                                cutSeconds: Double(preset.rawValue),
                                options: .init(
                                    showHLine: showHLine,
                                    showVLine: showVLine,
                                    showChevronL: showChevronL,
                                    showChevronR: showChevronR,
                                    showBlinkCircle: showBlinkCircle,
                                    logoImage: logoImage,
                                    logoText: logoText
                                ),
                                onProgress: { p in await MainActor.run { progress = p } }
                            )
                            await MainActor.run { exportURL = out; isExporting = false }
                        } catch {
                            await MainActor.run { isExporting = false }
                            print("Export error:", error)
                        }
                    }
                } label: {
                    Text("Xuất video MP4").font(.title3).bold()
                }
                .disabled(inputURL == nil || isExporting)
                
                if isExporting { ProgressView(value: progress).padding(.horizontal) }
                if let exportURL {
                    Text("Đã xuất: \(exportURL.lastPathComponent) (chạm để chia sẻ)")
                        .foregroundStyle(.green)
                        .onTapGesture { share(url: exportURL) }
                }
            }.padding()
        }
    }
}

// Helpers
struct TemporaryFile {
    static func write(data: Data, ext: String) throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(ext)
        try data.write(to: url)
        return url
    }
}

func share(url: URL) {
    let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    UIApplication.shared.connectedScenes
        .compactMap { ($0 as? UIWindowScene)?.keyWindow }
        .first?
        .rootViewController?
        .present(av, animated: true)
}

enum ImagePicker {
    static func pick(completion: @escaping (UIImage?) -> Void) {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.mediaTypes = ["public.image"]
        let delegate = PickerDelegate { image in completion(image) }
        picker.delegate = delegate
        PickerDelegate.store = delegate
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first?.rootViewController?
            .present(picker, animated: true)
    }
    private final class PickerDelegate: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        static var store: PickerDelegate?
        let onPick: (UIImage?) -> Void
        init(onPick: @escaping (UIImage?) -> Void) { self.onPick = onPick }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            let img = info[.originalImage] as? UIImage
            picker.dismiss(animated: true) { [onPick] in onPick(img); Self.store = nil }
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true) { [onPick] in onPick(nil); Self.store = nil }
        }
    }
}
