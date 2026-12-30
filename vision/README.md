# Marawder Vision

Optional container that analyzes previews for the server: faces, blur, closed eyes. It has no access to the database or to the originals, and never contacts the outside.

```
pip install -r requirements.txt
python marawder_vision.py            # port 8900
python -m unittest discover -s tests
```

License: AGPL-3.0. Models have their own licenses, see [models/README.md](models/README.md).
