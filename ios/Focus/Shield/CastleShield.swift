import ManagedSettings
import ManagedSettingsUI
import UIKit

final class CastleShield: ShieldConfigurationDataSource {
  private let ink = UIColor(red: 9/255, green: 11/255, blue: 13/255, alpha: 1)
  private let mint = UIColor(red: 98/255, green: 238/255, blue: 179/255, alpha: 1)

  private var mark: UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { renderer in
      let g = renderer.cgContext
      g.translateBy(x: 4, y: 6)
      g.scaleBy(x: 0.56, y: 0.56)
      g.setFillColor(mint.cgColor)
      g.move(to: .zero)
      for (x, y) in [(25,0),(25,24),(38,24),(38,0),(62,0),(62,24),(75,24),(75,0),
                     (100,0),(100,94),(68,94),(68,68)] {
        g.addLine(to: CGPoint(x: x, y: y))
      }
      g.addCurve(to: CGPoint(x: 32, y: 68), control1: CGPoint(x: 68, y: 44),
                 control2: CGPoint(x: 32, y: 44))
      g.addLine(to: CGPoint(x: 32, y: 94))
      g.addLine(to: CGPoint(x: 0, y: 94))
      g.closePath()
      g.fillPath()
    }
  }

  private func appearance(for name: String?) -> ShieldConfiguration {
    let resume = (try? FocusLedger.shared?.snapshot().resume) == true
    let app = name.flatMap { $0.isEmpty ? nil : $0 } ?? "this app"
    return ShieldConfiguration(
      backgroundBlurStyle: nil,
      backgroundColor: ink,
      icon: mark,
      title: .init(text: resume ? "Pick up where you left off." : "Before you scroll.", color: .white),
      subtitle: .init(text: "Finish your portfolio reel in Castle AM to continue to \(app).",
                      color: UIColor(white: 0.77, alpha: 1)),
      primaryButtonLabel: .init(text: resume ? "Resume brief" : "Watch brief", color: ink),
      primaryButtonBackgroundColor: mint,
      secondaryButtonLabel: .init(text: "Close app", color: .white))
  }

  override func configuration(shielding application: Application) -> ShieldConfiguration {
    appearance(for: application.localizedDisplayName)
  }
  override func configuration(shielding application: Application,
                              in category: ActivityCategory) -> ShieldConfiguration {
    appearance(for: application.localizedDisplayName)
  }
  override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
    appearance(for: "this site")
  }
  override func configuration(shielding webDomain: WebDomain,
                              in category: ActivityCategory) -> ShieldConfiguration {
    appearance(for: "this site")
  }
}
