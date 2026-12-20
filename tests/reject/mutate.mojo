from rapidgzip import Compressed

def main() raises:
    var original = List[UInt8](length=2, fill=0)
    var owner = Compressed(original^)
    var reader = owner.reader()
    original[0] = 0
    print(reader.tell())
