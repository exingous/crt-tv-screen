import CRTKit
import Foundation

if CommandLine.arguments.contains("--list-displays") {
    Diagnostics.printDisplays()
} else {
    CRTScreenApp.main()
}
