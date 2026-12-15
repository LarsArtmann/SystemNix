Title: Propagate the OIDC `picture` claim to the Home Assistant user's profile picture

Filed 2026-12-15 to christiaangoossens/hass-oidc-auth. Body:
---
TL;DR: The integration fetches userinfo but only copies the `display_name`/`username`/`groups` claims, so a provider's `picture` claim is dropped and the Home Assistant user (and its person entity) never gets the provider avatar. Feature request: propagate `picture` to the user's profile picture.

## Problem

Versions: hass-oidc-auth v1.4.0 (the current release), Home Assistant 2026.12.1, Pocket ID 2.14.0.

Pocket ID maps the user avatar into `picture` by default - `backend/internal/claimmappingpolicy/bootstrap.go:27` at `1021118`:

```go
{ClaimName: "picture", SourceType: MappingSourceUserField, SourceValue: string(UserFieldPicture), Scope: datatype.StringList{"profile"}, IDToken: true, UserInfo: true},
```

The integration requests that scope (`custom_components/auth_oidc/config/const.py:52`, `REQUIRED_SCOPES = "openid profile"`) and fetches userinfo (`custom_components/auth_oidc/tools/oidc_client.py:714`), but then:

- the merge loop only copies `groups`/`display_name`/`username` into the id_token (`tools/oidc_client.py:718-722`)
- the user-details dict carries only `sub`/`display_name`/`username`/`role` (`tools/oidc_client.py:736-744`)

`picture` arrives in `userinfo` and is discarded. `grep -ri picture` and `grep -ri avatar` over the component return zero hits in v1.4.0 and on `main` (`868beb1`).

Home Assistant cannot pick it up on its side either: the auth-provider contract has no picture field (`homeassistant/auth/models.py:148-154`, `UserMeta` is `name`/`is_active`/`group`/`local_only` in 2026.12.1), and a person entity only accepts a picture that was already uploaded to Home Assistant (`homeassistant/components/person/__init__.py:399-408`; the entity reads it from its config in `person/entity.py:70`). So there is no path at all from a provider avatar to the person page - today the only way is a manual upload through the profile UI.

## Goal

As a user behind an avatar-sending provider (Pocket ID, Authentik, Authelia, ...), I want the `picture` claim to become my Home Assistant user's profile picture, so the linked person entity shows the avatar on `/config/person` without a manual upload.

|                      | today                        | desired                      |
| -------------------- | ---------------------------- | ---------------------------- |
| OIDC sign-in         | works                        | same                         |
| User profile picture | never set from the provider  | set from the `picture` claim |
| Person entity avatar | empty until manual upload    | mirrors the provider avatar  |

The seam is `parse_user_details` in `tools/oidc_client.py` plus wherever the metadata is applied (`provider.py`, `async_user_meta_for_credentials`). Since HA's `UserMeta` cannot carry a picture, the component would need to download the claim's URL and set the user's picture through HA's own image/user APIs - a design choice I leave to you. A flag to disable the behavior makes sense too (some providers send oversized or non-image URLs).

Searched open and closed issues and PRs for `picture`/`avatar`/`profile`: nothing existing.

💘 Generated with Crush
