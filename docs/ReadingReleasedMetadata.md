# Reading released metadata from the Knowledge Graph

This guide shows how to read released openMINDS metadata from the production EBRAINS Knowledge Graph (KG) with `kglist` and `kgpull`. The [Getting Started](GettingStarted.md) tutorial covers writing to your own space on the pre-production server.

## Select the openMINDS version

The KG holds openMINDS v4 metadata. The toolbox converts KG instances with the openMINDS model version given by the `KgOpenMINDSVersion` preference (default 4), and `kglist`, `kgpull` and `kgsave` raise `OMKG:checkEnvironment:OpenMindsVersionMismatch` when another version is active. Select the version before the first call, with no openMINDS instances in memory, because MATLAB does not reload class definitions while instances of them exist:

```matlab
openminds.version(omkg.getpref("KgOpenMINDSVersion"))
```

## Choose the server

The `DefaultServer` preference is `PREPROD`, the pre-production KG. Released metadata is on the production server, `PROD`. Pass it per call with the `Server` option:

```matlab
datasetVersions = kglist("DatasetVersion", space="dataset", Server="PROD");
```

or set it as the default:

```matlab
omkg.setpref("DefaultServer", "PROD")
```

`omkg.setpref` saves the preferences to `fullfile(prefdir, "OMKGToolboxPreferences.mat")`, so the server stays `PROD` in every later session of the same MATLAB release until you set it back with `omkg.setpref("DefaultServer", "PREPROD")`. Run `omkg.getpref()` to see the current preferences.

## Choose the space

`kglist` lists one KG space, given by its `space` option. The default is the `DefaultSpace` preference, `myspace` in the tutorial, which holds only your own instances. Released instances are in shared spaces:

| Space | Holds, for example |
|---|---|
| `dataset` | `DatasetVersion`, `Dataset`, `FileRepository`, `Subject`, `TissueSample` |
| `common` | `Person`, `Organization`, `Funding` |
| `controlled` | controlled terms, such as `Species` and `Technique` (the default space of the `controlledTerms` module) |

`space="auto"` looks the space up for the listed type in `src/omkg/resources/defaults/default_spaces.json` with `omkg.util.resolveSpace`:

```matlab
people = kglist("Person", space="auto", Server="PROD");
```

`kglist` lists the `RELEASED` stage by default. `kgpull` returns the released copy of an instance, or its draft if the instance has not been released (`Stage=["RELEASED", "IN_PROGRESS"]`).

## Page through a type

`kglist` returns one page. `from` is the offset of the first instance, counted from 0, and `size` is the number of instances to request. The second output, `nextPageFcn`, lists the next page with the same options and advances the offset by the number of instances the page held, so it also pages through a server that returns fewer instances than `size`. It returns an empty array once the listing is exhausted:

```matlab
[datasetVersions, nextPage] = kglist("DatasetVersion", space="dataset", size=100, Server="PROD");
allDatasetVersions = datasetVersions;
while ~isempty(datasetVersions)
    [datasetVersions, nextPage] = nextPage();
    allDatasetVersions = [allDatasetVersions, datasetVersions]; %#ok<AGROW>
end
```

## Read linked instances

`kglist` and `kgpull` return a linked instance as a reference: an instance of the linked type whose `IsReference` property is true and which holds only its KG identifier. Its other properties are empty until the reference is resolved. A `DatasetVersion`'s `repository` is such a reference, so its `IRI` is empty after listing:

```matlab
datasetVersion = allDatasetVersions(1);
datasetVersion.repository.IsReference   % true
```

`resolve` downloads the linked instance and returns it:

```matlab
repository = datasetVersion.repository.resolve();
repository.IRI
```

`kgpull` resolves links while it downloads. `NumLinksToResolve` sets how many orders of links it follows:

```matlab
datasetVersion = kgpull(datasetVersionId, NumLinksToResolve=1, Server="PROD");
datasetVersion.repository.IRI
```

Each resolved link is one KG request. To read one linked type for many instances, list that type in its space and join the two lists on the KG identifier, the `id` property:

```matlab
% allRepositories: every FileRepository in the "dataset" space, paged as above
repositoryReferences = [allDatasetVersions.repository];
[isListed, index] = ismember([repositoryReferences.id], [allRepositories.id]);
```

Controlled terms are not downloaded. Under the default `ControlledInstanceIdentity` preference, `"openminds"`, a link to a controlled term such as a `Species` becomes the matching instance of the local openMINDS library, with its properties filled in. A controlled term the local library does not have stays a reference, with the warning `OMKG:ConvertKgNode:ControlledInstanceNotInLibrary`.

## Warnings while listing

Some KG instances hold properties that openMINDS v4 does not declare, for example a `type` on `DatasetVersion`. Their values are dropped, with the warning `OMKG:ConvertKgNode:UnsupportedProperty` naming the type and property. To hide it:

```matlab
warning("off", "OMKG:ConvertKgNode:UnsupportedProperty")
```
