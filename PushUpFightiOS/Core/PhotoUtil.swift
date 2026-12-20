import UIKit

/// Transforma a foto da galeria numa miniatura pequena (texto base64) que cabe no Firebase.
enum PhotoUtil {
    private static let size: CGFloat = 160

    static func fromData(_ data: Data) -> String? {
        guard let original = UIImage(data: data) else { return nil }
        let side = min(original.size.width, original.size.height)
        guard side > 0 else { return nil }
        let scale = size / side
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format)
        // recorta um quadrado no centro (o UIImage já aplica a rotação da foto ao desenhar)
        let image = renderer.image { _ in
            let w = original.size.width * scale
            let h = original.size.height * scale
            original.draw(in: CGRect(x: (size - w) / 2, y: (size - h) / 2, width: w, height: h))
        }
        return image.jpegData(compressionQuality: 0.8)?.base64EncodedString()
    }

    static func decode(_ base64: String?) -> UIImage? {
        guard let base64 = base64, !base64.isEmpty,
              let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else { return nil }
        return UIImage(data: data)
    }
}
