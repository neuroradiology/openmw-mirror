
interface IOMWModule {
    var interfaceName:String;
    @:native("interface") var interface_:String;
    var engineHandlers:String;
}

@:keep
class Player implements IOMWModule {

    public var interfaceName:String;

    @:native("interface")
    public var interface_:String;

    public var engineHandlers:String;

    public function new() {
        interfaceName = "foo";
        trace("Hello World");
        trace(this.interfaceName);
    }
}

var p = new Player();