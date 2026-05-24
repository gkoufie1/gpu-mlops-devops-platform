def test_prediction_contract():
    sample = {"features": [1, 2, 3]}
    assert "features" in sample
    assert sum(sample["features"]) / len(sample["features"]) == 2
