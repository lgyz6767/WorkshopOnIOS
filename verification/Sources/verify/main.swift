import Foundation
import WorkshopCore
#if canImport(Glibc)
import Glibc
setvbuf(stdout, nil, _IONBF, 0)
#endif

let args = CommandLine.arguments
print("WorkshopCore verification harness")
if args.count > 1, args[1] == "live" {
    try await LiveTests.run()
} else if args.count > 1, args[1] == "browse" {
    try await LiveTests.browse()
} else if args.count > 1, args[1] == "transport" {
    try await LiveTests.transport()
} else {
    try SelfTests.run()
}
