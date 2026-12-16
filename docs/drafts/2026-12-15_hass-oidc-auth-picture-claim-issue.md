Title: Propagate the OIDC `picture` claim to the Home Assistant user's profile picture

Venue: https://github.com/christiaangoossens/hass-oidc-auth/discussions/499 (Ideas). Timeline (CET): filed 2026-12-15 16:43 as issue #498 through the API; converted by the maintainer to an Ideas discussion at 17:07 (the repo routes feature requests there, `.github/ISSUE_TEMPLATE/config.yml`); body rewritten by the agent at 18:11 after a self-review (Pocket ID version corrected to 2.19.3, Home Assistant side made exact, suggested change added); footer and review line added by the owner at 03:26 on 2026-12-16. The repo's AI policy (`CONTRIBUTING.md` "AI use") wants the submitter to have reviewed the text and to answer questions without a bot; the owner's line below records that review. Body below is the live body (GraphQL read 2026-12-16 03:36, carriage returns stripped).

---
**TL;DR:** The integration fetches userinfo but keeps only the `display_name`, `username` and `groups` claims, so a provider's `picture` claim is dropped and the person it creates for the user never gets the provider avatar. Feature request: store the `picture` image and set it as the picture of the user's person.

**Versions:** Home Assistant Core 2026.12.1, integration v1.4.0 (`main` at `868beb1` checked too), Pocket ID 2.19.3.

## Problem

**1. The provider sends it.** With the `profile` scope requested, Pocket ID adds the avatar URL to the claims:

```go
// pocket-id v2.19.3, backend/internal/oidc/claims_service.go:169
claims["picture"] = s.baseURL + "/api/users/" + user.ID + "/profile-picture.png"
```

Its test pins that (`backend/internal/oidc/claims_service_test.go:180-188`), the discovery document lists `picture` under `claims_supported`, and the request log of my instance answers `200` on that path. On current `main` the route is registered public, no authentication (`backend/internal/users/module.go:185`, `authz.Public`, at `1021118`).

**2. The integration drops it.** `REQUIRED_SCOPES = "openid profile"` (`custom_components/auth_oidc/config/const.py:52`), userinfo is fetched (`tools/oidc_client.py:714`), then only three claims are taken over:

```python
# tools/oidc_client.py:718-722
for claim in (
    self.groups_claim,
    self.display_name_claim,
    self.username_claim,
):
```

The result has `sub`, `display_name`, `username` and `role` (`tools/oidc_client.py:736-744`), `UserDetails` has the same four fields (`tools/types.py:9-23`), and the `claims:` config knows only those three (`config/schema.py:101-108`). `grep -ri picture` and `grep -ri avatar` find nothing in v1.4.0 or on `main`. There is no setting for it.

**3. Home Assistant cannot fill the gap from the auth side.** `UserMeta` (`homeassistant/auth/models.py:148`) and `async_update_user` (`homeassistant/auth/__init__.py:380-387`) carry name, is_active, group and local_only, nothing else. The picture is a field of the person entry (`homeassistant/components/person/__init__.py:166`, `:176`), which the entity renders (`person/entity.py:70`).

**Reproduce:** sign in through Pocket ID with `features.automatic_person_creation` on (default), open `/config/person`. The new person has no picture.

Today it has to be set by hand in Home Assistant, user by user.

## Goal

As a user of a provider that issues `picture`, I want the avatar to land on my Home Assistant person, so it shows on `/config/person` and everywhere HA displays people, without uploading it a second time.

|                         | today                               | desired             |
| ----------------------- | ----------------------------------- | ------------------- |
| OIDC sign-in            | works                               | same                |
| `picture` claim         | fetched with userinfo, then dropped | stored and used     |
| Picture of the person   | empty until it is set by hand       | the provider avatar |
| Users without the claim | unchanged                           | unchanged           |

## Suggested change

Nothing new is needed in Home Assistant, so no core patching:

- **Store the image** the way the profile page does. The `image_upload` integration accepts gif, jpeg and png only, checks that Pillow can decode the file and caps it at 10 MB (`homeassistant/components/image_upload/__init__.py:87-92`, `:111`, `:31`), then serves it without authentication from `/api/image/serve/<id>/original` (`:194-196`).
- **Set it on the person.** The person storage collection takes `picture` on update (`homeassistant/components/person/__init__.py:176`). The "must be an uploaded image" rule (`:48-52`, `:399-410`) guards the self-service `person/update_own_profile` command only.

In the integration that could look like:

```python
# tools/types.py
class UserDetails(TypedDict):
    ...
    # URL of the user's picture, None if the claim is missing
    picture: str | None

# tools/oidc_client.py, parse_user_details(): read it like the other claims
"picture": self._get_string_claim(id_token, self.picture_claim),
```

and next to the person creation that `async_user_created` already does (`provider.py:320-343`, `_async_create_person` at `:345`): fetch the picture with a plain GET, store it through `image_upload`, then

```python
coll = hass.data[DATA_PERSON].storage_collection
coll.async_update_item(person_id, {CONF_PICTURE: f"/api/image/serve/{image_id}/original"})
```

Decisions I would leave to you:

- [ ] When to apply: only while the person has no picture, or follow the provider on every login (a `features.*` option)
- [ ] Fetching: `https` only, host allowlisted (the issuer origin by default), with a size cap, so a hostile or broken provider cannot use the integration as a request proxy
- [ ] A failed picture sync never blocks or delays the sign-in, only a warning like `_async_create_person` logs today
- [ ] Existing users get it on their next login, not only on first sign-in

I have not checked whether the frontend CSP allows pointing `picture` at the provider URL instead of storing a copy. Storing avoids that question.

Searched open and closed issues and PRs and the discussions for `picture`, `avatar` and `profile picture`: nothing existing.

💘 Generated with GLM-5.4 via Crush
_Edit: Read and reviewed by Lars Artmann (HUMAN)_

