#!/usr/bin/env swift
//
//  make-species-facts.swift
//
//  Builds PokeNotch/Pokemon/Encounters/SpeciesFactsData.swift: for every species
//  (#1–#1025), what it evolves from, how (the same PokéAPI path EvolutionGraph
//  follows for a default form), whether that parent is a baby, and its base stat
//  total. Wild levels (WildLevels.swift) are worked out from these facts with the
//  app's own EvolutionRuleResolver, so the two never disagree.
//
//  Runs only on a developer's Mac, never in the app (the app stays local). It reads
//  every evolution chain from the PokéAPI and the stats table from the PokéAPI's
//  own data on GitHub, about 550 requests in all.
//
//    swift scripts/make-species-facts.swift
//

import Foundation

let lastSpecies = 1025
let output = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("PokeNotch/Pokemon/Encounters/SpeciesFactsData.swift")

func fetch(_ url: String) async throws -> Data {
    var lastError: Error?
    for attempt in 0..<4 {
        do {
            let (data, response) = try await URLSession.shared.data(from: URL(string: url)!)
            if let http = response as? HTTPURLResponse, http.statusCode == 200 { return data }
            lastError = NSError(domain: "http", code: (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch { lastError = error }
        try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 1_000_000_000)
    }
    throw lastError!
}

func json(_ url: String) async throws -> [String: Any] {
    try JSONSerialization.jsonObject(with: try await fetch(url)) as! [String: Any]
}

func id(fromURL url: String) -> Int {
    Int(url.split(separator: "/").last.map(String.init) ?? "") ?? 0
}

/// Same as RegionalForms.isRegional.
let regions: Set<String> = ["alola", "galar", "hisui", "paldea"]
let excluded: Set<String> = ["totem", "cap", "zen", "gmax", "mega", "primal"]
func isRegional(_ name: String?) -> Bool {
    guard let name else { return false }
    let parts = name.lowercased().split(separator: "-").map(String.init)
    guard parts.count > 1, excluded.isDisjoint(with: parts) else { return false }
    return parts.dropFirst().contains(where: regions.contains)
}

func name(_ value: Any?) -> String? {
    (value as? [String: Any])?["name"] as? String
}

struct Fact {
    var parent = 0
    var code = "-"
    var babyParent = false
    var parentForm: String?
}

/// Same as EvolutionGraph.primaryDetail.
func primary(_ details: [[String: Any]]) -> [String: Any]? {
    let levelUp = details.filter { name($0["trigger"]) == "level-up" }
    if let bond = levelUp.first(where: { $0["min_happiness"] is Int || $0["min_affection"] is Int }) { return bond }
    if let leveled = levelUp.first(where: { ($0["min_level"] as? Int ?? 0) > 0 }) { return leveled }
    return details.first
}

/// "u50" level 50 · "uh" friendship · "t"/"tx" trade (with an item) · "ix" stone ·
/// "o" anything else · "n" no details at all.
func code(_ detail: [String: Any]?) -> String {
    guard let detail else { return "n" }
    let trigger = name(detail["trigger"])
    var code: String
    switch trigger {
    case "level-up": code = "u"
    case "trade": code = "t"
    case "use-item": code = "i"
    default: code = "o"
    }
    if let level = detail["min_level"] as? Int, level > 0 { code += String(level) }
    if detail["min_happiness"] is Int || detail["min_affection"] is Int { code += "h" }
    if detail["item"] is [String: Any] || detail["held_item"] is [String: Any] { code += "x" }
    return code
}

var facts: [Int: Fact] = [:]

func walk(_ link: [String: Any], parent: Int, parentIsBaby: Bool) {
    let species = link["species"] as! [String: Any]
    let speciesID = id(fromURL: species["url"] as! String)
    let isBaby = link["is_baby"] as? Bool ?? false
    let details = link["evolution_details"] as? [[String: Any]] ?? []
    var fact = Fact()
    if parent > 0 {
        fact.parent = parent
        fact.babyParent = parentIsBaby
        // The default form's path, as EvolutionGraph.options(for:form: nil) reads it.
        let applicable = details.filter { d in
            guard d["region"] is NSNull || d["region"] == nil else { return false }
            return !isRegional(name(d["required_pokemon_form"])) && !isRegional(name(d["evolved_pokemon_form"]))
        }
        if !applicable.isEmpty || details.isEmpty {
            fact.code = code(primary(applicable))
        } else {
            // Only a regional form evolves into it (Galarian Meowth → Perrserker).
            let regional = details.filter { isRegional(name($0["required_pokemon_form"])) }
            let detail = primary(regional)
            fact.code = code(detail)
            fact.parentForm = name(detail?["required_pokemon_form"])
        }
    }
    if speciesID <= lastSpecies { facts[speciesID] = fact }
    for child in link["evolves_to"] as? [[String: Any]] ?? [] {
        walk(child, parent: speciesID, parentIsBaby: isBaby)
    }
}

let list = try await json("https://pokeapi.co/api/v2/evolution-chain?limit=2000")
let urls = (list["results"] as! [[String: Any]]).map { $0["url"] as! String }
print("chains: \(urls.count)")

var chains: [[String: Any]] = []
for start in stride(from: 0, to: urls.count, by: 12) {
    let batch = Array(urls[start..<min(start + 12, urls.count)])
    let got = try await withThrowingTaskGroup(of: [String: Any].self) { group in
        for url in batch { group.addTask { try await json(url) } }
        var out: [[String: Any]] = []
        for try await chain in group { out.append(chain) }
        return out
    }
    chains += got
    print("  \(chains.count)/\(urls.count)", terminator: "\r")
}
print("")
for chain in chains { walk(chain["chain"] as! [String: Any], parent: 0, parentIsBaby: false) }

// Base stat totals of each species' default form (pokemon id == species id).
let csv = String(decoding: try await fetch(
    "https://raw.githubusercontent.com/PokeAPI/pokeapi/master/data/v2/csv/pokemon_stats.csv"), as: UTF8.self)
var bst: [Int: Int] = [:]
for line in csv.split(separator: "\n").dropFirst() {
    let cols = line.split(separator: ",", omittingEmptySubsequences: false)
    guard cols.count >= 3, let pokemon = Int(cols[0]), pokemon <= lastSpecies, let value = Int(cols[2]) else { continue }
    bst[pokemon, default: 0] += value
}

var missing: [Int] = []
var rows: [String] = []
for species in 1...lastSpecies {
    guard let fact = facts[species], let total = bst[species] else { missing.append(species); continue }
    var row = "\(species) \(fact.parent) \(fact.code) \(total)"
    if fact.babyParent { row += " b" }
    if let form = fact.parentForm { row += " \(form)" }
    rows.append(row)
}
guard missing.isEmpty else {
    print("missing species: \(missing)")
    exit(1)
}

let file = """
//
//  SpeciesFactsData.swift
//  PokeNotch
//
//  GENERATED by scripts/make-species-facts.swift from the PokéAPI. Don't edit by
//  hand: change the script and run it again.
//
//  One line per species: id, the species it evolves from (0 = none), how
//  (u50 level 50 · uh friendship · t trade · ix item · o other · n no details ·
//  "-" first form), base stat total, then "b" when the parent is a baby and the
//  parent's regional form when only that form evolves into it.
//

nonisolated enum SpeciesFactsData {
    static let rows = \"\"\"
\(rows.joined(separator: "\n"))
\"\"\"
}

"""
try file.write(to: output, atomically: true, encoding: .utf8)
print("wrote \(rows.count) species to \(output.path)")
