from rapidgzip import Compressed

def main() raises:
    var owner = Compressed(List[UInt8](length=2, fill=0))
    var reader = owner.reader()
    owner = Compressed(List[UInt8](length=2, fill=0))
    print(reader.tell())
