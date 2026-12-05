/// What `dn test --machine` prints for one passing and one failing test in
/// `/work/my_app/test/app_test.dart`.
const testMachineOutput = r'''
{"protocolVersion":"0.1.1","runnerVersion":"1.33.0","pid":1,"type":"start","time":0}
{"suite":{"id":0,"platform":"vm","path":"/work/my_app/test/app_test.dart"},"type":"suite","time":0}
{"test":{"id":1,"name":"loading /work/my_app/test/app_test.dart","suiteID":0,"groupIDs":[],"metadata":{"skip":false,"skipReason":null},"line":null,"column":null,"url":null},"type":"testStart","time":1}
{"count":1,"time":3,"type":"allSuites"}

[{"event":"test.startedProcess","params":{"vmServiceUri":null}}]
{"testID":1,"result":"success","skipped":false,"hidden":true,"type":"testDone","time":564}
{"group":{"id":2,"suiteID":0,"parentID":null,"name":"","metadata":{"skip":false,"skipReason":null},"testCount":2,"line":null,"column":null,"url":null},"type":"group","time":565}
{"test":{"id":3,"name":"adds one","suiteID":0,"groupIDs":[2],"metadata":{"skip":false,"skipReason":null},"line":5,"column":3,"url":"file:///work/my_app/test/app_test.dart"},"type":"testStart","time":566}
{"testID":3,"result":"success","skipped":false,"hidden":false,"type":"testDone","time":575}
{"test":{"id":4,"name":"subtracts one","suiteID":0,"groupIDs":[2],"metadata":{"skip":false,"skipReason":null},"line":9,"column":3,"url":"file:///work/my_app/test/app_test.dart"},"type":"testStart","time":576}
{"testID":4,"messageType":"print","message":"checking","type":"print","time":577}
{"testID":4,"error":"Expected: <1>\n  Actual: <2>","stackTrace":"test/app_test.dart 10:5","isFailure":true,"type":"error","time":578}
{"testID":4,"result":"failure","skipped":false,"hidden":false,"type":"testDone","time":579}
{"success":false,"type":"done","time":581}
''';
