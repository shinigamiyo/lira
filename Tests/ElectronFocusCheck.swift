import Foundation

@main enum ElectronFocusCheck {
    static func main() {
        for active in [true,false] {
            for electron in [true,false] {
                for global in [nil,1,2] as [Int?] {
                    var queried = false
                    let result = ElectronFocus.resolve(system:global,electron:electron,active:active) {
                        queried = true
                        return 1
                    }
                    let mayQuery = global == nil && active && electron
                    precondition(queried == mayQuery)
                    precondition(result == (mayQuery ? 1 : global))
                }
            }
        }
        print("12 focus routing cases passed")
    }
}
