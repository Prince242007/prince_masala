import 'package:flutter_test/flutter_test.dart';
import 'package:prince_masala/services/workspace.dart';
void main(){
  const real=ShopSpace.shop();
  final demo=ShopSpace.demo('testA');
  final other=ShopSpace.demo('testB');
  test('Demo paths are separate from shop and other reviewers',(){
    expect(real.database,'prince_masala.db');
    expect({real.database,demo.database,other.database}.length,3);
    for(final name in ['items','bills','shopRecords']){
      expect(real.path(name),name);
      expect(demo.path(name),'reviewSpaces/testA/$name');
      expect(demo.path(name),isNot(other.path(name)));
    }
    expect(()=>demo.path('users'),throwsArgumentError);
    expect(()=>ShopSpace.demo('bad/id'),throwsArgumentError);
  });
  test('Legacy backups only restore into shop',(){
    expect(real.accepts(null),isTrue);
    expect(demo.accepts(null),isFalse);
    expect(real.accepts(demo.archive),isFalse);
    expect(demo.accepts(real.archive),isFalse);
    expect(demo.accepts(other.archive),isFalse);
    expect(demo.accepts(demo.archive),isTrue);
  });
  test('No in-process switch from demo to shop or a different demo',(){
    expect(ShopSpace.bind(demo),isTrue);
    expect(ShopSpace.bind(real),isFalse);
    expect(ShopSpace.bind(other),isFalse);
    expect(ShopSpace.current.archive,demo.archive);
  });
}
