// Duet/Duet/Duet/App/AppAppearance.swift
import UIKit

enum AppAppearance {
    /// Use New York (the system serif) for navigation titles — the warm, editorial
    /// heading look. Only the FONT is set (not color/background), so the design-token
    /// colors still drive everything else. Called once at launch.
    static func configure() {
        func serif(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
            return UIFont(descriptor: descriptor, size: size)
        }
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: serif(34, .bold)]
        UINavigationBar.appearance().titleTextAttributes = [.font: serif(17, .semibold)]
    }
}
