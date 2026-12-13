// Generator Rex Recompiled — autor: Jhowzxcv (https://github.com/Jhowzxcv)
// Descompila as funções que referenciam strings ou endereços dados.
// Argumentos: <arquivo de saída> <alvo>...  — alvo = endereço hex (0x8211...) ou
// texto exato de uma string definida no programa. Para cada alvo, lista as
// referências e grava o C descompilado de cada função que referencia.
// Alvo "fn:0x8203..." descompila a função que começa nesse endereço (criada na
// memória se o Ghidra não a tinha; com -readOnly nada é gravado no projeto).
//@category GenRex
import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.Address;
import ghidra.program.model.listing.Data;
import ghidra.program.model.listing.DataIterator;
import ghidra.program.model.listing.Function;
import ghidra.program.model.symbol.Reference;

import java.io.PrintWriter;
import java.util.LinkedHashSet;
import java.util.Set;

public class DecompileRefs extends GhidraScript {
    @Override
    protected void run() throws Exception {
        String[] args = getScriptArgs();
        if (args.length < 2) {
            printerr("uso: DecompileRefs <saida.txt> <alvo>...");
            return;
        }
        // As rotinas de salvar/restaurar registradores do compilador (millicode
        // __savegprlr_N/__restgprlr_N etc., 0x82453200-0x82453600 neste XEX) voltam ao
        // chamador; o Ghidra as marcou como "no return" e cortava toda função que as chama.
        for (Function m : currentProgram.getFunctionManager().getFunctions(
                toAddr(0x82453200L), true)) {
            if (m.getEntryPoint().getOffset() >= 0x82453600L) break;
            if (m.hasNoReturn()) m.setNoReturn(false);
        }
        DecompInterface dec = new DecompInterface();
        dec.openProgram(currentProgram);
        try (PrintWriter out = new PrintWriter(args[0], "UTF-8")) {
            for (int i = 1; i < args.length; i++) {
                String target = args[i];
                if (target.startsWith("fn:0x")) {
                    // fn:0xINICIO ou fn:0xINICIO-0xFIM (fim exclusivo, do mapa do codegen):
                    // com o fim, o trecho é limpo e desmontado de novo, para seguir o fluxo
                    // depois das chamadas ao millicode que o Ghidra tratava como sem retorno.
                    String[] range = target.substring(3).split("-");
                    Address entry = toAddr(Long.parseLong(range[0].substring(2), 16));
                    Function fn = getFunctionAt(entry);
                    if (fn != null) removeFunction(fn);  // refaz o corpo com o millicode corrigido
                    if (range.length > 1) {
                        Address end = toAddr(Long.parseLong(range[1].substring(2), 16) - 1);
                        clearListing(entry, end);
                    }
                    disassemble(entry);
                    fn = createFunction(entry, null);
                    out.println("==== função: " + target);
                    if (fn == null) {
                        out.println("(não foi possível criar a função)");
                        continue;
                    }
                    DecompileResults r1 = dec.decompileFunction(fn, 120, monitor);
                    out.println("---- " + fn.getName() + " @ " + fn.getEntryPoint());
                    out.println(r1.decompileCompleted() ? r1.getDecompiledFunction().getC() : "(falhou: " + r1.getErrorMessage() + ")");
                    continue;
                }
                Set<Address> addrs = new LinkedHashSet<>();
                if (target.startsWith("0x")) {
                    addrs.add(toAddr(Long.parseLong(target.substring(2), 16)));
                } else {
                    DataIterator it = currentProgram.getListing().getDefinedData(true);
                    while (it.hasNext() && !monitor.isCancelled()) {
                        Data d = it.next();
                        Object v = d.getValue();
                        if (v instanceof String && ((String) v).equals(target)) addrs.add(d.getAddress());
                    }
                }
                out.println("==== alvo: " + target + " -> " + addrs);
                Set<Function> funcs = new LinkedHashSet<>();
                for (Address a : addrs) {
                    for (Reference r : getReferencesTo(a)) {
                        Function f = getFunctionContaining(r.getFromAddress());
                        out.println("  ref de " + r.getFromAddress() + " (" + r.getReferenceType() + ") em "
                                + (f == null ? "?" : f.getName() + "@" + f.getEntryPoint()));
                        if (f != null) funcs.add(f);
                    }
                }
                for (Function f : funcs) {
                    DecompileResults res = dec.decompileFunction(f, 120, monitor);
                    out.println("---- " + f.getName() + " @ " + f.getEntryPoint());
                    out.println(res.decompileCompleted() ? res.getDecompiledFunction().getC() : "(falhou: " + res.getErrorMessage() + ")");
                }
            }
        }
        println("GENREX decompile: ok -> " + args[0]);
    }
}
