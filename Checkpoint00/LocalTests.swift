import Foundation
import SQLite3
@main enum Tests {
    static func main(){
        func w(_ start:Double,_ end:Double)->DateInterval{
            DateInterval(start:Date(timeIntervalSince1970:start),end:Date(timeIntervalSince1970:end))
        }
        precondition(!Check.conflict([]))
        precondition(!Check.conflict([w(10,20),w(0,10)]))
        precondition(Check.conflict([w(5,6),w(0,10)]))
        precondition(!Check.conflict([w(0,10),w(1,1)]))
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:file) }
        var db:OpaquePointer?
        precondition(sqlite3_open(file.path,&db)==SQLITE_OK)
        defer { sqlite3_close(db) }
        func exec(_ sql:String){precondition(sqlite3_exec(db,sql,nil,nil,nil)==SQLITE_OK)}
        exec("CREATE TABLE message (is_from_me INTEGER,service TEXT,text TEXT,attributedBody BLOB)")
        exec("INSERT INTO message VALUES(1,'iMessage','out',NULL),(0,'SMS','sms',NULL)")
        precondition(Check.message(file.path).hasPrefix("Readable"))
        exec("INSERT INTO message VALUES(0,'iMessage',NULL,x'01')")
        precondition(Check.message(file.path).hasPrefix("Incoming"))
        print("PASS: 4 overlap checks and 2 synthetic Messages checks")
    }
}
