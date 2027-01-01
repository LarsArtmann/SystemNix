# Build guard for the Tika server paired with Paperless (services.paperless,
# 2027-01-01).
#
# WHY: paperless-ngx reads Office and e-mail files through a Tika server, and
# two parties pin the two sides: nixpkgs moves the package of services.tika,
# and paperless-ngx's client (tika-client 1.0.0) decides the routes. From the
# day Tika 4.3.0 arrived (2026-12-31) the server answered 404 on the multipart
# text route the client reads every file with, each Office consume failed its
# task, and every unit read active. A version is not the contract; the routes
# are.
#
#   paperless-tika-routes: starts the server the host pairs with paperless
#     (the same derivation the unit runs) on the build's own loopback and
#     calls the three routes the pinned paperless-ngx calls, with a Word and
#     an Excel file built here, and reads the marker word out of each answer.
#     Red means the pairing is broken again (a consume would fail), whatever
#     the two versions say.
{ inputs, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      system,
      ...
    }:
    lib.mkIf (system == "x86_64-linux") {
      checks.paperless-tika-routes =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          inherit (host.services) tika paperless;
          # The derivation the unit runs: the NixOS module overrides the same two arguments.
          paired = tika.package.override {
            inherit (tika) enableOcr;
            enableGui = false;
          };
          port = toString tika.port;
          curl = lib.getExe pkgs.curl;
          zip = lib.getExe pkgs.zip;
          md = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
          mx = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

          # The smallest Word and Excel files whose text Tika reads: the package
          # relationships, the content types and one run with the marker word.
          marker = "TIKAROUTEPROBE";
          docxTypes = pkgs.writeText "docx-content-types.xml" ''
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
              <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
              <Default Extension="xml" ContentType="application/xml"/>
              <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
            </Types>
          '';
          docxRels = pkgs.writeText "docx-rels.xml" ''
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
            </Relationships>
          '';
          docxDocument = pkgs.writeText "docx-document.xml" ''
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
              <w:body><w:p><w:r><w:t>${marker} word</w:t></w:r></w:p></w:body>
            </w:document>
          '';
          xlsxTypes = pkgs.writeText "xlsx-content-types.xml" ''
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
              <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
              <Default Extension="xml" ContentType="application/xml"/>
              <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
              <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
            </Types>
          '';
          xlsxRels = pkgs.writeText "xlsx-rels.xml" ''
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
            </Relationships>
          '';
          xlsxWorkbook = pkgs.writeText "xlsx-workbook.xml" ''
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
              <sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets>
            </workbook>
          '';
          xlsxWorkbookRels = pkgs.writeText "xlsx-workbook-rels.xml" ''
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
            </Relationships>
          '';
          xlsxSheet = pkgs.writeText "xlsx-sheet1.xml" ''
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
              <sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>${marker} sheet</t></is></c></row></sheetData>
            </worksheet>
          '';
          buffer = pkgs.writeText "tika-buffer.txt" "${marker} buffer";
        in
        pkgs.runCommand "paperless-tika-routes-${paired.version}-for-paperless-${paperless.package.version}"
          {
            passthru.pairing = {
              tika = paired.version;
              paperless = paperless.package.version;
            };
          }
          ''
            export JAVA_TOOL_OPTIONS=-Xmx2G

            mkdir -p docx/_rels docx/word
            cp ${docxTypes} "docx/[Content_Types].xml"
            cp ${docxRels} docx/_rels/.rels
            cp ${docxDocument} docx/word/document.xml
            ( cd docx && ${zip} -q -X ../sample.docx '[Content_Types].xml' _rels/.rels word/document.xml )

            mkdir -p xlsx/_rels xlsx/xl/_rels xlsx/xl/worksheets
            cp ${xlsxTypes} "xlsx/[Content_Types].xml"
            cp ${xlsxRels} xlsx/_rels/.rels
            cp ${xlsxWorkbook} xlsx/xl/workbook.xml
            cp ${xlsxWorkbookRels} xlsx/xl/_rels/workbook.xml.rels
            cp ${xlsxSheet} xlsx/xl/worksheets/sheet1.xml
            ( cd xlsx && ${zip} -q -X ../sample.xlsx '[Content_Types].xml' _rels/.rels xl/workbook.xml xl/_rels/workbook.xml.rels xl/worksheets/sheet1.xml )

            ${paired}/bin/tika-server --host 127.0.0.1 --port ${port} > tika.log 2>&1 &
            pid=$!
            code=000
            for _ in $(seq 1 90); do
              code=$(${curl} -s -o version.txt -w '%{http_code}' --max-time 3 "http://127.0.0.1:${port}/version" || true)
              [ "$code" = 200 ] && break
              sleep 2
            done
            if [ "$code" != 200 ]; then
              echo "Tika ${paired.version} did not answer /version on the loopback port ${port} of the build"
              tail -n 30 tika.log
              kill $pid 2>/dev/null || true
              exit 1
            fi

            fail=0
            # One call: name, verb, route, file, mime type. The answer lands in <name>.body.
            call() {
              local name=$1 verb=$2 route=$3 file=$4 mime=$5 got
              if [ "$verb" = POST ]; then
                got=$(${curl} -s -o "$name.body" -w '%{http_code}' --max-time 120 -X POST -F "file=@$file;type=$mime" "http://127.0.0.1:${port}$route" || true)
              else
                got=$(${curl} -s -o "$name.body" -w '%{http_code}' --max-time 120 -X PUT -H "Content-Type: $mime" --data-binary "@$file" "http://127.0.0.1:${port}$route" || true)
              fi
              echo "$verb $route ($name): $got"
              [ "$got" = 200 ] || fail=1
            }
            expects() {
              # The marker word (or the given string) must be in the answer of <name>.
              if ! grep -q "$2" "$1.body"; then
                echo "$1: the answer does not hold '$2': $(head -c 200 "$1.body")"
                fail=1
              fi
            }

            call text-from-word POST /tika/form/text sample.docx ${md}
            expects text-from-word ${marker}
            call text-from-excel POST /tika/form/text sample.xlsx ${mx}
            expects text-from-excel ${marker}
            call metadata-from-word POST /meta/form sample.docx ${md}
            expects metadata-from-word Content-Type
            call text-from-buffer PUT /tika/text ${buffer} text/plain
            expects text-from-buffer ${marker}

            kill $pid 2>/dev/null || true
            wait $pid 2>/dev/null || true

            {
              echo "Tika $(cat version.txt | tr -d '\n') on 127.0.0.1:${port}, paired with paperless-ngx ${paperless.package.version}"
              echo "fail=$fail"
            } > $out
            [ "$fail" = 0 ] || exit 1
          '';
    };
}
