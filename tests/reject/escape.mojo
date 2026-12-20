from rapidgzip import Reader, Compressed

def escape() raises -> Reader[]:
    var owner = Compressed(List[UInt8](length=2, fill=0))
    return owner.reader()

def main() raises:
    print(escape().tell())
