defmodule Drips.Resource.BaseTest do
  use ExUnit.Case, async: true

  alias Ash.Resource.Info
  alias Drips.Resource.BaseTest.DefaultResource
  alias Drips.Resource.BaseTest.GlobalMultitenancyResource
  alias Drips.Resource.BaseTest.NoMultitenancyResource
  alias Drips.Resource.BaseTest.NoPrimaryKeyResource
  alias Drips.Resource.BaseTest.NoTimestampsResource
  alias Drips.Resource.BaseTest.OptOutAllResource

  describe "default configuration" do
    test "adds attribute-based multitenancy keyed on private non-null :organization_id" do
      # When
      org_rel = Info.relationship(DefaultResource, :organization)
      org_id_attr = Info.attribute(DefaultResource, :organization_id)

      # Then
      assert Info.multitenancy_strategy(DefaultResource) == :attribute
      assert Info.multitenancy_attribute(DefaultResource) == :organization_id
      assert Info.multitenancy_global?(DefaultResource) == false

      assert org_rel.type == :belongs_to
      assert org_rel.destination == Drips.Organizations.Organization
      assert org_rel.allow_nil? == false
      assert org_rel.public? == false

      assert org_id_attr.type == Ash.Type.UUIDv7
      assert org_id_attr.allow_nil? == false
      assert org_id_attr.public? == false
    end

    test "adds a uuid_v7 :id primary key" do
      # When
      id_attr = Info.attribute(DefaultResource, :id)
      primary_key = Info.primary_key(DefaultResource)

      # Then
      assert primary_key == [:id]
      assert id_attr.type == Ash.Type.UUIDv7
      assert id_attr.primary_key? == true
      assert id_attr.allow_nil? == false
      assert id_attr.writable? == false
      assert id_attr.public? == true
      assert id_attr.default == (&Ash.UUIDv7.generate/0)
    end

    test "adds :inserted_at create_timestamp and :updated_at update_timestamp" do
      # When
      inserted_at = Info.attribute(DefaultResource, :inserted_at)
      updated_at = Info.attribute(DefaultResource, :updated_at)

      # Then
      assert inserted_at.type == Ash.Type.UtcDatetimeUsec
      assert inserted_at.allow_nil? == false
      assert inserted_at.writable? == false
      assert inserted_at.match_other_defaults? == true
      assert inserted_at.default == (&DateTime.utc_now/0)
      assert inserted_at.update_default == nil

      assert updated_at.type == Ash.Type.UtcDatetimeUsec
      assert updated_at.allow_nil? == false
      assert updated_at.writable? == false
      assert updated_at.match_other_defaults? == true
      assert updated_at.default == (&DateTime.utc_now/0)
      assert updated_at.update_default == (&DateTime.utc_now/0)
    end
  end

  describe "primary_key? false" do
    test "does not add :id while still adding timestamps" do
      # When
      id_attr = Info.attribute(NoPrimaryKeyResource, :id)
      inserted_at = Info.attribute(NoPrimaryKeyResource, :inserted_at)
      updated_at = Info.attribute(NoPrimaryKeyResource, :updated_at)

      # Then
      assert is_nil(id_attr)
      assert Info.primary_key(NoPrimaryKeyResource) == [:code]
      assert not is_nil(inserted_at)
      assert not is_nil(updated_at)
    end
  end

  describe "timestamps? false" do
    test "does not add timestamps while still adding :id primary key" do
      # When
      id_attr = Info.attribute(NoTimestampsResource, :id)
      inserted_at = Info.attribute(NoTimestampsResource, :inserted_at)
      updated_at = Info.attribute(NoTimestampsResource, :updated_at)

      # Then
      assert not is_nil(id_attr)
      assert Info.primary_key(NoTimestampsResource) == [:id]
      assert is_nil(inserted_at)
      assert is_nil(updated_at)
    end
  end

  describe "multitenancy? false" do
    test "does not configure multitenancy or add :organization relationship" do
      # When
      org_rel = Info.relationship(NoMultitenancyResource, :organization)
      org_id_attr = Info.attribute(NoMultitenancyResource, :organization_id)

      # Then
      assert is_nil(Info.multitenancy_strategy(NoMultitenancyResource))
      assert is_nil(org_rel)
      assert is_nil(org_id_attr)
    end
  end

  describe "global? true" do
    test "enables global access on attribute-based multitenancy" do
      # When
      strategy = Info.multitenancy_strategy(GlobalMultitenancyResource)
      attribute = Info.multitenancy_attribute(GlobalMultitenancyResource)
      global? = Info.multitenancy_global?(GlobalMultitenancyResource)

      # Then
      assert strategy == :attribute
      assert attribute == :organization_id
      assert global? == true
    end
  end

  describe "primary_key? false, timestamps? false, and multitenancy? false" do
    test "adds neither :id, timestamps, nor multitenancy" do
      # When
      id_attr = Info.attribute(OptOutAllResource, :id)
      inserted_at = Info.attribute(OptOutAllResource, :inserted_at)
      updated_at = Info.attribute(OptOutAllResource, :updated_at)
      org_rel = Info.relationship(OptOutAllResource, :organization)

      # Then
      assert is_nil(id_attr)
      assert is_nil(inserted_at)
      assert is_nil(updated_at)
      assert is_nil(org_rel)
      assert is_nil(Info.multitenancy_strategy(OptOutAllResource))
      assert Info.primary_key(OptOutAllResource) == [:code]
    end
  end
end
