// Exporta, depois da análise do Ghidra, os dados que a Fase 2/3 usa:
//   functions.csv  entrada, menor e maior endereço do corpo, bytes, nome, thunk
//   blocks.csv     blocos de memória (seções) com permissões
//   strings.tsv    strings definidas (endereço, tipo, texto) — para identificar
//                  engine e bibliotecas
// Uso (headless): -postScript ExportProgramInfo.java <pasta de saída>
// A saída deriva do jogo: fica em logs/ (gitignored) e não vai para agentes.
//@category GenRex
import java.io.File;
import java.io.PrintWriter;
import java.nio.charset.StandardCharsets;

import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.AddressSetView;
import ghidra.program.model.data.StringDataInstance;
import ghidra.program.model.listing.Data;
import ghidra.program.model.listing.DataIterator;
import ghidra.program.model.listing.Function;
import ghidra.program.model.listing.FunctionIterator;
import ghidra.program.model.mem.MemoryBlock;

public class ExportProgramInfo extends GhidraScript {

    private static String clean(String s) {
        return s.replace('\t', ' ').replace('\r', ' ').replace('\n', ' ');
    }

    @Override
    protected void run() throws Exception {
        String[] args = getScriptArgs();
        File dir = new File(args.length > 0 ? args[0] : ".");
        dir.mkdirs();

        int functions = 0;
        try (PrintWriter w = new PrintWriter(new File(dir, "functions.csv"), StandardCharsets.UTF_8)) {
            w.println("entry,min,max,bytes,name,thunk");
            FunctionIterator it = currentProgram.getFunctionManager().getFunctions(true);
            while (it.hasNext() && !monitor.isCancelled()) {
                Function f = it.next();
                AddressSetView body = f.getBody();
                if (body.isEmpty()) {
                    continue;
                }
                w.printf("0x%08X,0x%08X,0x%08X,%d,%s,%s%n",
                    f.getEntryPoint().getOffset(), body.getMinAddress().getOffset(),
                    body.getMaxAddress().getOffset(), body.getNumAddresses(),
                    f.getName().replace(',', '_'), f.isThunk());
                functions++;
            }
        }

        try (PrintWriter w = new PrintWriter(new File(dir, "blocks.csv"), StandardCharsets.UTF_8)) {
            w.println("name,start,end,bytes,read,write,execute,initialized");
            for (MemoryBlock b : currentProgram.getMemory().getBlocks()) {
                w.printf("%s,0x%08X,0x%08X,%d,%s,%s,%s,%s%n", b.getName().replace(',', '_'),
                    b.getStart().getOffset(), b.getEnd().getOffset(), b.getSize(),
                    b.isRead(), b.isWrite(), b.isExecute(), b.isInitialized());
            }
        }

        int strings = 0;
        try (PrintWriter w = new PrintWriter(new File(dir, "strings.tsv"), StandardCharsets.UTF_8)) {
            w.println("address\ttype\ttext");
            DataIterator it = currentProgram.getListing().getDefinedData(true);
            while (it.hasNext() && !monitor.isCancelled()) {
                Data d = it.next();
                if (!d.hasStringValue()) {
                    continue;
                }
                String text = StringDataInstance.getStringDataInstance(d).getStringValue();
                if (text == null) {
                    continue;
                }
                w.printf("0x%08X\t%s\t%s%n", d.getAddress().getOffset(),
                    d.getDataType().getName(), clean(text));
                strings++;
            }
        }
        println(String.format("GENREX export: %d funcoes, %d strings -> %s", functions, strings, dir));
    }
}
