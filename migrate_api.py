from pathlib import Path
p=Path('lib/shop_database.dart')
s=p.read_text(encoding='utf-8')
s=s[:s.index('class ShopDatabase extends ChangeNotifier')]
s=s.replace("import 'dart:convert';","import 'repositories/api_repository.dart';").replace("import 'package:shared_preferences/shared_preferences.dart';","").replace("import 'repositories/shop_seed.dart' as initial;","")
s+="""
class ShopDatabase extends ChangeNotifier {
  final ApiRepository api;
  ShopDatabase({ApiRepository? repository}):api=repository??ApiRepository();
  Map<String,List<ShopRecord>> rows={for(final key in entityNames.keys)key:[]};
  Map<String,List<ShopRecord>> refs={};
  List<ShopRecord> current=[];
  int total=0,page=1,size=10;
  bool loading=false;
  String? error,notice;
  String _type='products';
  Map<String,String> _query={};
  int _generation=0;
  Future<void> load() => loadPage(_type,_query);
  Future<void> loadPage(String type,Map<String,String> query)async{
    if(!entityNames.containsKey(type))return;
    _type=type;_query={...query};
    final generation=++_generation;
    loading=true;error=null;notifyListeners();
    try{
      final result=await api.list(type,query);
      if(generation!=_generation)return;
      current=(result['items'] as List).map((e)=>decodeRecord(type,Map<String,dynamic>.from(e))).toList();
      for(final key in rows.keys){rows[key]=refs[key]??[];}
      rows[type]=current;
      total=result['total'] as int;page=result['page'] as int;size=result['size'] as int;
    }on ApiFailure catch(e){if(generation!=_generation||e.cancelled)return;error=e.message;current=[];}
    finally{if(generation==_generation){loading=false;notifyListeners();}}
  }
  Future<void> references()async{
    for(final type in ['suppliers','brands','categories']){
      refs[type]=(await api.references(type)).map((e)=>decodeRecord(type,e)).toList();
      if(type!=_type)rows[type]=refs[type]!;
    }
    notifyListeners();
  }
  Future<ShopRecord> getRecord(String type,String id)async=>decodeRecord(type,await api.get(type,id));
  Future<void> save(String type,ShopRecord record,{bool create=false})async{
    await api.save(type,create?null:record.id,record.data);
    refs.remove(type);
  }
  Future<void> remove(String type,List<String> ids,{bool hard=false,bool restore=false})async{
    await api.remove(type,ids,hard:hard,restore:restore);
    refs.remove(type);await load();
  }
  Future<void> sell(String id)async{await api.sell(id);await load();}
  void cancelList(){_generation++;api.cancelList();}
  @override
  void dispose(){api.dispose();super.dispose();}
}
"""
p.write_text(s,encoding='utf-8')
p=Path('lib/management_app.dart')
s=p.read_text(encoding='utf-8')
s=s.replace("import 'validators.dart';","import 'validators.dart';\nimport 'repositories/api_repository.dart' show ApiFailure;")
s=s.replace('ShopDatabase()..load()','ShopDatabase()')
start=s.index('    var rows = db.rows[type]!')
end=s.index('    final fields = fieldsFor(type)',start)
s=s[:start]+"""    final rows = db.current;
    final size = db.size;
    final pages = (db.total / size).ceil().clamp(1,100000);
    final page = db.page;
    final visible = rows;
"""+s[end:]
s=s.replace("${rows.length}", "${db.total}")
needle='  Timer? timer;'
s=s.replace(needle,needle+"""
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(!mounted)return;
      context.read<ShopDatabase>().loadPage(widget.type,widget.uri.queryParameters);
      context.read<ShopDatabase>().references().catchError((Object e){});
    });
  }
""",1)
s=s.replace('      selected.clear();\n      timer?.cancel();','''      selected.clear();
      timer?.cancel();
      WidgetsBinding.instance.addPostFrameCallback((_){
        if(mounted)context.read<ShopDatabase>().loadPage(widget.type,widget.uri.queryParameters);
      });''',1)
s=s.replace('final values = <String, dynamic>{};','final values = <String, dynamic>{};\n  Map<String,String> serverErrors={};\n  bool preparing=true;\n  String? prepareError;')
start=s.index('    final r = context',s.index('class _RecordFormState'))
end=s.index('\n  Future<void> leave()',start)
s=s[:start]+"""    prepare();
  }
  Future<void> prepare()async{
    try{
      final db=context.read<ShopDatabase>();
      await db.references();
      final r=widget.id==null?null:await db.getRecord(widget.type,widget.id!);
      values.addAll(r?.data??{});
      final card=values['card'];
      values['cardNumber']=card is Map?card['number']??'':'';
      values['cardPoints']=card is Map?card['points']??'':'';
    }catch(e){prepareError=e.toString();}
    if(mounted)setState(()=>preparing=false);
  }
"""+s[end:]
s=s.replace('    if (!form.currentState!.validate()) return;','    if(saving)return;\n    serverErrors.clear();\n    if (!form.currentState!.validate()) return;',1)
s=s.replace('          deleted: old?.deleted ?? false,\n        ),\n      );','          deleted: old?.deleted ?? false,\n        ),\n        create:widget.id==null,\n      );')
needle="    } catch (e) {"
pos=s.index(needle,s.index('  Future<void> save()'))
s=s[:pos]+"""    } on ApiFailure catch(e){
      if(mounted){
        setState(()=>serverErrors=e.fields);
        form.currentState!.validate();
        if(e.fields.isEmpty)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.message)));
      }
"""+s[pos:].replace('    } catch (e) {','    } catch (e) {',1)
# The preceding inserted catch includes its closing brace via the next catch.
s=s.replace('    return PopScope(','''    if(preparing)return const Scaffold(body:Center(child:CircularProgressIndicator()));
    if(prepareError!=null)return Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
      Text(prepareError!),TextButton(onPressed:(){setState((){prepareError=null;preparing=true;});prepare();},child:const Text('Повторить'))])));
    return PopScope(''',1)
s=s.replace('                    validator: (v) {','                    validator: (v) {\n                      if(serverErrors.containsKey(f))return serverErrors[f];')
start=s.index("                      if ((f == 'sku' || f == 'email')")
end=s.index('                      return null;',start)
s=s[:start]+s[end:]
s=s.replace("final options = db\n", "final options = db\n")
s=s.replace("db.rows[f == 'supplier' ? 'suppliers' : f]!", "(db.refs[f == 'supplier' ? 'suppliers' : f]??[])")
# Load detail directly from the API, even after refresh.
start=s.index('class RecordDetail extends StatelessWidget')
end=s.index('class RecordForm extends StatefulWidget',start)
s=s[:start]+"""
class RecordDetail extends StatelessWidget {
  final String type,id;
  const RecordDetail({super.key,required this.type,required this.id});
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Карточка'),leading:IconButton(onPressed:()=>context.go('/$type'),icon:const Icon(Icons.arrow_back))),
    body:FutureBuilder<ShopRecord>(
      future:context.read<ShopDatabase>().getRecord(type,id),
      builder:(context,snapshot){
        if(snapshot.connectionState!=ConnectionState.done)return const Center(child:CircularProgressIndicator());
        if(snapshot.hasError)return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
          Text('${snapshot.error}'),TextButton(onPressed:()=>context.go('/$type'),child:const Text('Вернуться к списку'))]));
        final record=snapshot.data!;
        return ListView(padding:const EdgeInsets.all(24),children:[
          Text(record.name,style:Theme.of(context).textTheme.headlineMedium),
          for(final e in record.data.entries)Text('${labels[e.key]??e.key}: ${e.value}'),
          FilledButton(onPressed:()=>context.go('/$type/$id/edit'),child:const Text('Изменить')),
          if(type=='products')FilledButton(onPressed:()async{
            try{await context.read<ShopDatabase>().sell(id);if(context.mounted)context.go('/products');}
            catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
          },child:const Text('Продать 1 шт.')),
        ]);
      },
    ),
  );
}

"""+s[end:]
p.write_text(s,encoding='utf-8')
