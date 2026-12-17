import Foundation
final class Mock:URLProtocol {
    static var folder=false
    static var files=[String:Data]()
    static var methods=[String]()
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest {request}
    override func stopLoading(){}
    override func startLoading(){
        let method=request.httpMethod!
        let url=request.url!
        precondition(url.host=="dav.jianguoyun.com" && url.scheme=="https")
        Self.methods.append(method)
        var status=401
        if request.value(forHTTPHeaderField:"Authorization")=="Basic "+Data("u:p".utf8).base64EncodedString(){
            switch method {
            case "PROPFIND":status=Self.folder ? 207 : 404
            case "MKCOL":Self.folder=true;status=201
            case "PUT":
                status=Self.files[url.path]==nil ? 201 : 204
                if let data=request.httpBody {Self.files[url.path]=data}
                else if let stream=request.httpBodyStream {
                    stream.open()
                    defer{stream.close()}
                    var b=[UInt8](repeating:0,count:64)
                    let n=stream.read(&b,maxLength:b.count)
                    Self.files[url.path]=Data(b.prefix(n))
                }
            default:fatalError()
            }
        }
        client?.urlProtocol(self,didReceive:HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
}
func tr(_ zh:String,_ en:String)->String{en}
let kConfigFolderPath="/tmp"
let config=URLSessionConfiguration.ephemeral
config.protocolClasses=[Mock.self]
let client=NutstoreClient()
let url=NutstoreClient.destination("测试 #1")!
precondition(NutstoreClient.destination("../bad")==nil && NutstoreClient.destination(".core")==nil)
precondition(client.send("u","bad",config:config)==401 && !Mock.folder)
precondition(client.send("u","p",config:config)==1 && Mock.folder)
precondition(client.send("u","p",config:config)==1)
for body in ["first","second"]{
    precondition(client.send("u","p",file:url,data:Data(body.utf8),config:config)==1)
}
precondition(Mock.files.count==1 && Mock.files["/dav/ZeroTrust/测试 #1.yaml"]==Data("second".utf8))
precondition(Mock.methods==["PROPFIND","PROPFIND","MKCOL","PROPFIND","PUT","PUT"])
print("WebDAV mock passed")
import Cocoa
extension NSAlert {static func alert(with:String){fatalError("Unexpected UI")}}
let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
defer {try? FileManager.default.removeItem(at:root)}
for name in ["a.yaml","a.yml","b.YML",".hidden.yaml","note.txt","empty.yaml"] {
    try Data((name=="empty.yaml" ? "" : name).utf8).write(to:root.appendingPathComponent(name))
}
try FileManager.default.createSymbolicLink(at:root.appendingPathComponent("link.yaml"),withDestinationURL:root.appendingPathComponent("a.yaml"))
try FileManager.default.createDirectory(at:root.appendingPathComponent("nested.yaml"),withIntermediateDirectories:false)
let names=try WebDAVBackup.files(in:root).map{$0.lastPathComponent}
precondition(names==["a.yaml","b.YML"])
print("Folder scan passed")
